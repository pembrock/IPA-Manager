using System.Buffers.Binary;
using System.IO.Compression;
using System.Text;
using System.Text.RegularExpressions;
using System.Xml;
using System.Xml.Linq;
using IPA_Manager.Application;
using IPA_Manager.Domain;
namespace IPA_Manager.Infrastructure;

public sealed class IpaInspector : IIpaInspector
{
    public Task<IpaEntry> InspectAsync(string path, CancellationToken token = default) => Task.Run(() => Inspect(path, token), token);
    private static IpaEntry Inspect(string path, CancellationToken token)
    {
        using var file = File.OpenRead(path);
        using var reader = new BinaryReader(file, Encoding.UTF8, true);
        if (file.Length < 22)
            throw new InvalidDataException("Некорректный ZIP.");
        file.Position = Math.Max(0, file.Length - 65557);
        var tail = reader.ReadBytes((int)(file.Length - file.Position));
        int end = -1;
        for (int i = tail.Length - 22; i >= 0; i--)
            if (U32(tail, i) == 0x06054b50 && i + 22 + U16(tail, i + 20) == tail.Length)
            {
                end = i;
                break;
            }
        if (end < 0 || U16(tail, end + 4) != 0 || U16(tail, end + 6) != 0 || U16(tail, end + 10) == 65535 || U32(tail, end + 16) == uint.MaxValue)
            throw new InvalidDataException("Некорректный ZIP или ZIP64.");
        int count = U16(tail, end + 10);
        file.Position = U32(tail, end + 16);
        string? name = null;
        for (int i = 0; i < count; i++)
        {
            token.ThrowIfCancellationRequested();
            var header = reader.ReadBytes(46);
            if (header.Length != 46 || U32(header, 0) != 0x02014b50)
                throw new InvalidDataException("Повреждён каталог ZIP.");
            var n = Encoding.UTF8.GetString(reader.ReadBytes(U16(header, 28)));
            file.Seek(U16(header, 30) + U16(header, 32), SeekOrigin.Current);
            if (n.Contains('\\') || n.Split('/').Any(p => p == "..") || n.StartsWith('/'))
                throw new InvalidDataException("Небезопасный путь ZIP.");
            if (Regex.IsMatch(n, @"^Payload/[^/]+\.app/Info\.plist$"))
            {
                if (name != null || (U32(header, 38) >> 16 & 0xf000) == 0xa000 || (U16(header, 8) & 1) != 0 || U32(header, 24) >= 16777216)
                    throw new InvalidDataException("Неоднозначный или небезопасный Info.plist.");
                name = n;
            }
        }
        if (name == null)
            throw new InvalidDataException("Payload/*.app/Info.plist не найден.");
        file.Position = 0;
        using var zip = new ZipArchive(file, ZipArchiveMode.Read, true);
        var entry = zip.GetEntry(name) ?? throw new InvalidDataException();
        using var stream = entry.Open();
        using var data = new MemoryStream();
        var buffer = new byte[8192];
        int read;
        while ((read = stream.Read(buffer)) > 0)
        {
            token.ThrowIfCancellationRequested();
            if (data.Length + read >= 16777216)
                throw new InvalidDataException("Info.plist слишком велик.");
            data.Write(buffer, 0, read);
        }
        var values = Plist.Read(data.ToArray());
        string Get(string key, string fallback) => values.GetValueOrDefault(key) is { Length: > 0 } v ? v : fallback;
        var bundle = Get("CFBundleIdentifier", "");
        if (bundle.Length == 0)
            throw new InvalidDataException("Bundle ID отсутствует.");
        return new(path, Get("CFBundleDisplayName", Get("CFBundleName", System.IO.Path.GetFileNameWithoutExtension(path))), bundle, Get("CFBundleShortVersionString", Get("CFBundleVersion", "?")), Get("MinimumOSVersion", "?"), file.Length);
    }
    private static ushort U16(byte[] b, int o) => BinaryPrimitives.ReadUInt16LittleEndian(b.AsSpan(o, 2));
    private static uint U32(byte[] b, int o) => BinaryPrimitives.ReadUInt32LittleEndian(b.AsSpan(o, 4));
}
public static class Plist
{
    public static Dictionary<string, string> Read(byte[] data)
    {
        if (data.AsSpan().StartsWith("bplist00"u8))
            return Binary(data);
        using var stream = new MemoryStream(data);
        using var xr = XmlReader.Create(stream, new XmlReaderSettings { DtdProcessing = DtdProcessing.Ignore, XmlResolver = null, MaxCharactersInDocument = 16777216 });
        var root = XDocument.Load(xr).Root?.Element("dict") ?? throw new InvalidDataException("Некорректный plist.");
        var elements = root.Elements().ToArray();
        var result = new Dictionary<string, string>();
        for (int i = 0; i + 1 < elements.Length; i += 2)
        {
            if (elements[i].Name.LocalName != "key")
                throw new InvalidDataException();
            result[elements[i].Value] = elements[i + 1].Value;
        }
        return result;
    }
    private static Dictionary<string, string> Binary(byte[] b)
    {
        if (b.Length < 40)
            throw new InvalidDataException();
        int trailer = b.Length - 32, offsetSize = b[trailer + 6], refSize = b[trailer + 7];
        ulong Num(int at, int size)
        {
            if (size < 1 || size > 8 || at < 0 || at > b.Length - size)
                throw new InvalidDataException("Некорректный binary plist.");
            ulong n = 0;
            for (int i = 0; i < size; i++)
                n = (n << 8) | b[at + i];
            return n;
        }
        int count = checked((int)Num(trailer + 8, 8)), top = checked((int)Num(trailer + 16, 8)), table = checked((int)Num(trailer + 24, 8));
        if (count < 1 || count > 1000000 || top >= count || table < 8 || table + (long)count * offsetSize > trailer)
            throw new InvalidDataException();
        int Offset(int id)
        {
            if (id < 0 || id >= count)
                throw new InvalidDataException();
            int at = checked((int)Num(table + id * offsetSize, offsetSize));
            if (at < 8 || at >= table)
                throw new InvalidDataException();
            return at;
        }
        (int type, int length, int start) Header(int id)
        {
            int at = Offset(id), type = b[at] >> 4, len = b[at] & 15;
            at++;
            if (len == 15)
            {
                int marker = b[at++];
                if ((marker >> 4) != 1 || (marker & 15) > 3)
                    throw new InvalidDataException();
                int size = 1 << (marker & 15);
                len = checked((int)Num(at, size));
                at += size;
            }
            return (type, len, at);
        }
        string Str(int id)
        {
            var (t, n, at) = Header(id);
            if (n > 16777216)
                throw new InvalidDataException();
            return t switch
            {
                5 => Encoding.ASCII.GetString(b, at, n),
                6 => Encoding.BigEndianUnicode.GetString(b, at, checked(n * 2)),
                _ => ""
            };
        }
        var (type, length, start) = Header(top);
        if (type != 13 || length > 100000 || start + (long)length * refSize * 2 > table)
            throw new InvalidDataException();
        var result = new Dictionary<string, string>();
        for (int i = 0; i < length; i++)
            result[Str(checked((int)Num(start + i * refSize, refSize)))] = Str(checked((int)Num(start + (length + i) * refSize, refSize)));
        return result;
    }
}
