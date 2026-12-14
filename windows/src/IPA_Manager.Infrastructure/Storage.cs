using System.Runtime.InteropServices;
using System.Security.AccessControl;
using System.Security.Principal;
using System.Text.Json;
using IPA_Manager.Domain;
namespace IPA_Manager.Infrastructure;

public sealed class Storage
{
    public string Root
    {
        get;
    }
    public string Home => System.IO.Path.Combine(Root, "BackendHome"); public string Active => System.IO.Path.Combine(Home, ".ipatool");
    public SavedState State
    {
        get; private set;
    }
    public string? LoadError
    {
        get; private set;
    }
    public Storage(string? root = null)
    {
        Root = root ?? Environment.GetEnvironmentVariable("IPA_MANAGER_DATA_DIR") ?? System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "IPA Manager");
        Directory.CreateDirectory(Root);
        Restrict(Root);
        Directory.CreateDirectory(Active);
        try
        {
            State = File.Exists(PathFor("state.json")) ? JsonSerializer.Deserialize<SavedState>(File.ReadAllText(PathFor("state.json"))) ?? throw new InvalidDataException("Empty state") : new();
            if (State.Schema != 1)
                throw new InvalidDataException("Unsupported schema");
        }
        catch (Exception ex) when (ex is JsonException or InvalidDataException) { LoadError = "Не удалось прочитать state.json. Исходный файл сохранён. Восстановите резервную копию или выберите другую папку данных."; State = new(); State.Settings.FirstRun = false; }
    }
    public string PathFor(string name)
    {
        if (name != System.IO.Path.GetFileName(name))
            throw new InvalidDataException("Небезопасное имя файла хранилища.");
        return System.IO.Path.Combine(Root, name);
    }
    public void Save()
    {
        if (LoadError != null)
            throw new InvalidDataException(LoadError);
        Atomic(PathFor("state.json"), JsonSerializer.SerializeToUtf8Bytes(State));
    }
    public string RecoverToDefault()
    {
        if (LoadError == null)
            throw new InvalidOperationException();
        var backup = PathFor("state.preserved." + Guid.NewGuid().ToString("N") + ".json");
        File.Copy(PathFor("state.json"), backup, false);
        State = new();
        State.Settings.FirstRun = false;
        LoadError = null;
        Save();
        return backup;
    }
    public static void Atomic(string path, byte[] bytes)
    {
        var temp = path + "." + Guid.NewGuid().ToString("N") + ".tmp";
        using (var file = new FileStream(temp, FileMode.CreateNew, FileAccess.Write, FileShare.None))
        {
            file.Write(bytes);
            file.Flush(true);
        }
        File.Move(temp, path, true);
    }
    public static void Restrict(string path)
    {
        var security = new DirectorySecurity();
        security.SetAccessRuleProtection(true, false);
        security.AddAccessRule(new FileSystemAccessRule(WindowsIdentity.GetCurrent().User!, FileSystemRights.FullControl, InheritanceFlags.ContainerInherit | InheritanceFlags.ObjectInherit, PropagationFlags.None, AccessControlType.Allow));
        new DirectoryInfo(path).SetAccessControl(security);
    }
    public static readonly string[] SessionFiles = ["adi-state", "storefront", "name", "cookies", "login", "keychain-passphrase", "account"];
    public Dictionary<string, byte[]> Capture() => SessionFiles.Where(n => File.Exists(System.IO.Path.Combine(Active, n))).ToDictionary(n => n, n => File.ReadAllBytes(System.IO.Path.Combine(Active, n)));
    public void Apply(Dictionary<string, byte[]> files)
    {
        foreach (var n in SessionFiles)
        {
            var p = System.IO.Path.Combine(Active, n);
            if (files.TryGetValue(n, out var bytes))
                Atomic(p, bytes);
            else if (File.Exists(p))
                File.Delete(p);
        }
    }
    public void Snapshot(string id) => Atomic(PathFor(id + ".vault"), Dpapi.Protect(JsonSerializer.SerializeToUtf8Bytes(Capture())));
    public void Restore(string id) => Apply(JsonSerializer.Deserialize<Dictionary<string, byte[]>>(Dpapi.Unprotect(File.ReadAllBytes(PathFor(id + ".vault")))) ?? throw new InvalidDataException());
    public string Passphrase()
    {
        var p = System.IO.Path.Combine(Active, "keychain-passphrase");
        if (File.Exists(p))
        {
            var hex = File.ReadAllText(p).Trim();
            return System.Text.Encoding.Unicode.GetString(Dpapi.Unprotect(Convert.FromHexString(hex)));
        }
        if (File.Exists(System.IO.Path.Combine(Active, "account")))
            return "";
        var value = Guid.NewGuid().ToString("N");
        Atomic(p, System.Text.Encoding.UTF8.GetBytes(Convert.ToHexString(Dpapi.Protect(System.Text.Encoding.Unicode.GetBytes(value)))));
        return value;
    }
}
public static class Dpapi
{
    [StructLayout(LayoutKind.Sequential)]
    private struct Blob
    {
        public int Length; public IntPtr Data;
    }
    [DllImport("crypt32.dll", SetLastError = true)] private static extern bool CryptProtectData(ref Blob input, string? description, IntPtr entropy, IntPtr reserved, IntPtr prompt, int flags, out Blob output);
    [DllImport("crypt32.dll", SetLastError = true)] private static extern bool CryptUnprotectData(ref Blob input, IntPtr description, IntPtr entropy, IntPtr reserved, IntPtr prompt, int flags, out Blob output);
    [DllImport("kernel32.dll")] private static extern IntPtr LocalFree(IntPtr ptr);
    public static byte[] Protect(byte[] data) => Transform(data, true); public static byte[] Unprotect(byte[] data) => Transform(data, false);
    private static byte[] Transform(byte[] data, bool protect)
    {
        var input = new Blob { Length = data.Length, Data = Marshal.AllocHGlobal(data.Length) };
        try
        {
            Marshal.Copy(data, 0, input.Data, data.Length);
            Blob output;
            bool ok = protect ? CryptProtectData(ref input, null, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, 1, out output) : CryptUnprotectData(ref input, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, 1, out output);
            if (!ok)
                throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
            try
            {
                var result = new byte[output.Length];
                Marshal.Copy(output.Data, result, 0, result.Length);
                return result;
            }
            finally { LocalFree(output.Data); }
        }
        finally { Marshal.Copy(new byte[data.Length], 0, input.Data, data.Length); Marshal.FreeHGlobal(input.Data); }
    }
}
