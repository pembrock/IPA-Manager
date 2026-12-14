using IPA_Manager.Domain;
using Microsoft.VisualBasic.FileIO;
namespace IPA_Manager.Infrastructure;

public sealed class Library(Storage storage, IpaInspector inspector)
{
    public async Task<IpaEntry> Import(string source, CancellationToken token = default)
    {
        await inspector.InspectAsync(source, token);
        Directory.CreateDirectory(storage.State.Settings.DownloadDirectory);
        var target = System.IO.Path.Combine(storage.State.Settings.DownloadDirectory, Guid.NewGuid().ToString("N") + "_" + System.IO.Path.GetFileNameWithoutExtension(source) + ".ipa");
        try
        {
            await using (var input = File.OpenRead(source))
            await using (var output = new FileStream(target, FileMode.CreateNew))
            {
                await input.CopyToAsync(output, token);
            }
            return await Register(target, token);
        }
        catch { if (File.Exists(target)) File.Move(target, target + ".partial"); throw; }
    }
    public async Task<IpaEntry> Register(string path, CancellationToken token)
    {
        var ipa = await inspector.InspectAsync(path, token);
        storage.State.Library.RemoveAll(x => x.Path == path);
        storage.State.Library.Add(ipa);
        try
        {
            storage.Save();
        }
        catch { storage.State.Library.Remove(ipa); throw; }
        return ipa;
    }
    public void Export(IEnumerable<IpaEntry> entries, string folder)
    {
        foreach (var ipa in entries)
            File.Copy(ipa.Path, System.IO.Path.Combine(folder, System.IO.Path.GetFileName(ipa.Path)), false);
    }
    public void Recycle(IEnumerable<IpaEntry> entries)
    {
        foreach (var ipa in entries)
        {
            FileSystem.DeleteFile(ipa.Path, UIOption.OnlyErrorDialogs, RecycleOption.SendToRecycleBin, UICancelOption.ThrowException);
            storage.State.Library.Remove(ipa);
            storage.Save();
        }
    }
}
