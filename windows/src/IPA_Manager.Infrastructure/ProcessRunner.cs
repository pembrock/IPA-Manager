using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Channels;
using IPA_Manager.Application;
using IPA_Manager.Domain;
namespace IPA_Manager.Infrastructure;

public sealed class ProcessRunner : IProcessRunner
{
    public async Task<ProcessResult> RunAsync(string exe, IEnumerable<string> args, string home, TimeSpan timeout, CancellationToken token = default, Func<string, StreamWriter, Task>? consume = null, bool capture = true)
    {
        token.ThrowIfCancellationRequested();
        Directory.CreateDirectory(home);
        var info = new ProcessStartInfo(exe) { UseShellExecute = false, CreateNoWindow = true, RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true, StandardOutputEncoding = Encoding.UTF8, StandardErrorEncoding = Encoding.UTF8, WorkingDirectory = home };
        foreach (var arg in args)
            info.ArgumentList.Add(arg);
        info.Environment["HOME"] = home;
        info.Environment["USERPROFILE"] = home;
        if ((info.ArgumentList.Count >= 2 && info.ArgumentList[0] == "auth" && info.ArgumentList[1] == "login") || (System.IO.Path.GetFileName(exe).StartsWith("ipatool", StringComparison.OrdinalIgnoreCase) && info.ArgumentList.Count > 0 && info.ArgumentList[0] is "download" or "purchase" or "list-purchases" or "list-versions" or "get-version-metadata"))
            return await ConPty.RunAsync(info, timeout, token, consume, capture);
        using var job = new ProcessJob();
        using var process = new Process { StartInfo = info };
        process.Start();
        try
        {
            job.Assign(process);
        }
        catch { process.Kill(true); throw; }
        var output = new StringBuilder();
        var sync = new object();
        using var deadline = new CancellationTokenSource(timeout);
        using var linked = CancellationTokenSource.CreateLinkedTokenSource(token, deadline.Token);
        var channel = Channel.CreateBounded<string>(new BoundedChannelOptions(128) { SingleReader = true, FullMode = BoundedChannelFullMode.Wait });
        using var registration = linked.Token.Register(() => { try { job.Kill(); if (!process.HasExited) process.Kill(true); } catch (InvalidOperationException) { } });
        async Task Drain(StreamReader reader)
        {
            try
            {
                var chars = new char[2048];
                int n;
                while ((n = await reader.ReadAsync(chars)) > 0)
                {
                    var chunk = new string(chars, 0, n);
                    if (capture)
                        lock (sync)
                        {
                            if (output.Length + n > 16 * 1024 * 1024)
                                throw new InvalidDataException("Ответ backend превышает допустимый размер.");
                            output.Append(chunk);
                        }
                    if (consume != null)
                        await channel.Writer.WriteAsync(chunk, linked.Token);
                }
            }
            catch { job.Kill(); throw; }
        }
        async Task Consume()
        {
            if (consume == null)
                return;
            try
            {
                await foreach (var chunk in channel.Reader.ReadAllAsync(linked.Token))
                    await consume(chunk, process.StandardInput).WaitAsync(linked.Token);
            }
            catch { job.Kill(); throw; }
        }
        var drains = Task.WhenAll(Drain(process.StandardOutput), Drain(process.StandardError));
        async Task FinishDrains()
        {
            try
            {
                await drains;
            }
            finally { channel.Writer.TryComplete(); }
        }
        try
        {
            await Task.WhenAll(process.WaitForExitAsync(), FinishDrains(), Consume());
        }
        catch (OperationCanceledException) when (linked.IsCancellationRequested) { job.Kill(); await process.WaitForExitAsync(); }
        catch { job.Kill(); throw; }
        return new(process.ExitCode, token.IsCancellationRequested, deadline.IsCancellationRequested, output.ToString());
    }
    public static string CleanAnsi(string value) => Regex.Replace(Regex.Replace(value, @"\x1B\][^\x07]*(?:\x07|\x1B\\)", ""), @"\x1B\[[0-?]*[ -/]*[@-~]", "");
    public static string Safe(string value)
    {
        value = Regex.Replace(value, @"\x1B\[[0-?]*[ -/]*[@-~]", "");
        value = Regex.Replace(value, @"[\w.+-]+@[\w.-]+", "[account]");
        value = Regex.Replace(value, @"\b[0-9a-fA-F-]{20,}\b", "[identifier]");
        value = Regex.Replace(value, @"(?i)(password|passphrase|cookie|token|dsid|authorization)\s*[:=]\s*\S+", "$1=[redacted]");
        return value.Length > 16000 ? value[^16000..] : value;
    }
}
internal sealed class ProcessJob : IDisposable
{
    private IntPtr handle = CreateJobObject(IntPtr.Zero, null);
    public ProcessJob()
    {
        if (handle == IntPtr.Zero)
            throw new System.ComponentModel.Win32Exception();
        var limits = new ExtendedLimits();
        limits.Basic.LimitFlags = 0x2000;
        int size = Marshal.SizeOf<ExtendedLimits>();
        var pointer = Marshal.AllocHGlobal(size);
        try
        {
            Marshal.StructureToPtr(limits, pointer, false);
            if (!SetInformationJobObject(handle, 9, pointer, (uint)size))
                throw new System.ComponentModel.Win32Exception();
        }
        finally { Marshal.FreeHGlobal(pointer); }
    }
    public void Assign(Process process)
    {
        if (!AssignProcessToJobObject(handle, process.Handle))
            throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
    }
    public void Kill()
    {
        if (handle != IntPtr.Zero)
            TerminateJobObject(handle, 1);
    }
    public void Dispose()
    {
        if (handle != IntPtr.Zero)
        {
            CloseHandle(handle);
            handle = IntPtr.Zero;
        }
    }
    [StructLayout(LayoutKind.Sequential)]
    private struct BasicLimits
    {
        public long PerProcess, PerJob; public uint LimitFlags; public UIntPtr Minimum, Maximum; public uint Active; public UIntPtr Affinity; public uint Priority, Scheduling;
    }
    [StructLayout(LayoutKind.Sequential)]
    private struct IoCounters
    {
        public ulong Read, Write, Other, ReadBytes, WriteBytes, OtherBytes;
    }
    [StructLayout(LayoutKind.Sequential)]
    private struct ExtendedLimits
    {
        public BasicLimits Basic; public IoCounters Io; public UIntPtr ProcessMemory, JobMemory, PeakProcess, PeakJob;
    }
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] private static extern IntPtr CreateJobObject(IntPtr attributes, string? name);
    [DllImport("kernel32.dll", SetLastError = true)] private static extern bool SetInformationJobObject(IntPtr job, int cls, IntPtr data, uint length);
    [DllImport("kernel32.dll", SetLastError = true)] private static extern bool AssignProcessToJobObject(IntPtr job, IntPtr process);
    [DllImport("kernel32.dll")] private static extern bool TerminateJobObject(IntPtr job, uint exitCode);
    [DllImport("kernel32.dll")] private static extern bool CloseHandle(IntPtr handle);
}
public sealed class LoginPrompts
{
    private string buffer = ""; private bool email, password; public bool Status204
    {
        get; private set;
    }
    public List<string> Consume(string chunk)
    {
        buffer += chunk;
        buffer = Regex.Replace(buffer, @"\x1B\[[0-?]*[ -/]*[@-~]", "");
        Status204 |= Regex.IsMatch(buffer, @"status\s*=\s*204");
        var events = new List<string>();
        if (!email && buffer.Contains("Enter email:"))
        {
            email = true;
            events.Add("email");
        }
        if (!password && buffer.Contains("Enter password:"))
        {
            password = true;
            events.Add("password");
        }
        int at;
        while ((at = buffer.IndexOf("Enter 2FA code:", StringComparison.Ordinal)) >= 0)
        {
            events.Add("code");
            buffer = buffer[(at + 15)..];
        }
        if (buffer.Length > 8192)
            buffer = buffer[^4096..];
        return events;
    }
}
public sealed class TransferParser
{
    private string buffer = ""; public bool Error
    {
        get; private set;
    }
    public double? Fraction
    {
        get; private set;
    }
    public void Consume(string chunk, bool install)
    {
        buffer += chunk;
        buffer = Regex.Replace(buffer, @"\x1B\[[0-?]*[ -/]*[@-~]", "");
        var frames = buffer.Split(['\r', '\n']);
        for (int i = 0; i < frames.Length - 1; i++)
            Parse(frames[i], install);
        buffer = frames[^1];
        Parse(buffer, install);
        if (buffer.Length > 8192)
            buffer = buffer[^4096..];
    }
    private void Parse(string frame, bool install)
    {
        Error |= Regex.IsMatch(frame, @"(?im)^\s*(?:error:|ERR\s)");
        var m = Regex.Match(frame, install ? @"^(?:Install:|Upgrade:).*\((\d+(?:\.\d+)?)%\)" : @"(?:PROGRESS:\s*|\b)(\d+(?:\.\d+)?)%");
        if (!install && !m.Success)
            m = Regex.Match(frame, @"PROGRESS:\s*(\d+(?:\.\d+)?)");
        if (m.Success && double.TryParse(m.Groups[1].Value, System.Globalization.CultureInfo.InvariantCulture, out var p) && p >= 0 && p <= 100)
            Fraction = p / 100;
    }
}
