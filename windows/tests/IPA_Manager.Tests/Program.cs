using System.IO.Compression;
using System.Security.Cryptography;
using System.Text;
using IPA_Manager.Infrastructure;
if (args.Length > 2 && args[0] == "auth" && args[1] == "login" && args[2] == "--fixture-big") { Console.Write(new string('x', 17 * 1024 * 1024)); return; }
if (args.Length > 2 && args[0] == "auth" && args[1] == "login" && args[2] == "--fixture-wait") { await Task.Delay(30000); return; }
if (args.Length > 2 && args[0] == "auth" && args[1] == "login" && args[2] == "--fixture")
{
    if (Console.IsInputRedirected)
    {
        Console.WriteLine("redirected handle=" + NativeProbe.GetStdHandle(-10) + " mode=" + NativeProbe.GetConsoleMode(NativeProbe.GetStdHandle(-10), out var mode) + " error=" + System.Runtime.InteropServices.Marshal.GetLastWin32Error());
        Environment.ExitCode = 10;
        return;
    }
    foreach (var prompt in new[] { "Enter email:", "Enter password:", "Enter 2FA code:" })
    {
        Console.Write(prompt);
        if (await Console.In.ReadLineAsync() != "fixture")
        {
            Environment.ExitCode = 11;
            return;
        }
    }
    return;
}
if (args.FirstOrDefault() == "--child") { switch (args[1]) { case "pipes": for (int i = 0; i < 1000; i++) { Console.Out.Write(new string('a', 100)); Console.Error.Write(new string('b', 100)); } break; case "wait": await Task.Delay(30000); break; case "prompt": Console.Write("Enter ema"); await Task.Delay(20); Console.Write("il:"); Console.Write(await Console.In.ReadLineAsync()); break; } return; }
var failures = new List<string>();
int passed = 0;
async Task Test(string name, Func<Task> body) { try { await body(); Console.WriteLine("PASS " + name); passed++; } catch (Exception ex) { failures.Add(name); Console.WriteLine("FAIL " + name + ": " + ex.Message); } }
void Assert(bool value, string detail = "assertion") { if (!value) throw new Exception(detail); }
var root = Path.Combine(AppContext.BaseDirectory, "fixtures", Guid.NewGuid().ToString("N"));
Directory.CreateDirectory(root);
string Zip(string name, string plist, bool duplicate = false, bool traversal = false) { var path = Path.Combine(root, name + ".ipa"); using var z = ZipFile.Open(path, ZipArchiveMode.Create); using (var w = new StreamWriter(z.CreateEntry("Payload/Test.app/Info.plist").Open())) w.Write(plist); if (duplicate) { using var w = new StreamWriter(z.CreateEntry("Payload/Other.app/Info.plist").Open()); w.Write(plist); } if (traversal) z.CreateEntry("../bad"); return path; }
const string xml = "<?xml version='1.0'?><plist version='1.0'><dict><key>CFBundleIdentifier</key><string>com.example.test</string><key>CFBundleDisplayName</key><string>Тест العربية</string><key>CFBundleShortVersionString</key><string>1.2</string><key>MinimumOSVersion</key><string>16.0</string></dict></plist>";
await Test("4.6.5 exclusions and unknown kinds", () =>
{
    foreach (var kind in new[] { "TopUp", "Subscription", "In-App Purchase", "Ringtone", "Book", "Playlist", "Song", " video ", "Movie", "MOVIE (HD)" })
        Assert(!Backend.IncludeKind(kind));
    Assert(Backend.IncludeKind("") && Backend.IncludeKind("Universal App"));
    return Task.CompletedTask;
});
await Test("Account isolation, storefront fallback, owner mismatch and versions", async () =>
{
    var s = new Storage(Path.Combine(root, "regions"));
    s.State.Accounts = [new("a", "a@example.invalid"), new("b", "b@example.invalid")];
    s.State.Current = "a";
    s.Apply(new() { ["account"] = "b"u8.ToArray() });
    s.Snapshot("b");
    s.Apply(new() { ["account"] = "a"u8.ToArray(), ["adi-state"] = [42] });
    s.Snapshot("a");
    var region = " storefront=\"US\"";
    var wrong = false;
    var fixture = new IPA_Manager.Tests.FixtureRunner(args =>
    {
        var owner = File.ReadAllText(Path.Combine(s.Active, "account"));
        if (wrong && owner == "b") owner = "x";
        return new(0, false, false, args[0] == "auth" ? $"email={owner}@example.invalid{region}" : "externalVersionIdentifiers=[123,\"456\",123]");
    });
    var backend = new Backend(s, fixture);
    var auth = new Authentication(s, backend);
    await auth.Restore();
    region = "";
    await auth.Switch("b", default);
    Assert(!s.Capture().ContainsKey("adi-state") && !s.Capture().ContainsKey("storefront"));
    await auth.Switch("a", default);
    wrong = true;
    try { await auth.Switch("b", default); throw new Exception("accepted"); }
    catch (InvalidDataException) { Assert(s.State.Current == "a" && s.Capture()["adi-state"][0] == 42); }
    Assert(File.ReadAllText(Path.Combine(s.Active, "storefront")) == "US");
    Assert((await backend.Versions("123", default)).SequenceEqual(["123", "456"]));
});
var inspector = new IpaInspector();
var valid = Zip("valid", xml);
await Test("XML IPA metadata", async () => { var e = await inspector.InspectAsync(valid); Assert(e.BundleId == "com.example.test" && e.Name == "Тест العربية" && e.MinimumOS == "16.0"); });
await Test("Reject ambiguous plist", async () => { try { await inspector.InspectAsync(Zip("ambiguous", xml, true)); throw new Exception("accepted"); } catch (InvalidDataException) { } });
await Test("Reject traversal", async () => { try { await inspector.InspectAsync(Zip("traversal", xml, false, true)); throw new Exception("accepted"); } catch (InvalidDataException) { } });
await Test("Reject missing bundle", async () => { try { await inspector.InspectAsync(Zip("missing", "<plist><dict/></plist>")); throw new Exception("accepted"); } catch (InvalidDataException) { } });
await Test("Binary plist", () => { var b = new List<byte>("bplist00"u8.ToArray()); var offsets = new List<byte>(); void Str(string text) { offsets.Add((byte)b.Count); if (text.Length < 15) b.Add((byte)(0x50 + text.Length)); else { b.Add(0x5f); b.Add(0x10); b.Add((byte)text.Length); } b.AddRange(Encoding.ASCII.GetBytes(text)); } Str("CFBundleIdentifier"); Str("com.example.binary"); offsets.Add((byte)b.Count); b.AddRange([0xd1, 0, 1]); int table = b.Count; b.AddRange(offsets); var trailer = new byte[32]; trailer[6] = 1; trailer[7] = 1; trailer[15] = 3; trailer[23] = 2; trailer[31] = (byte)table; b.AddRange(trailer); Assert(Plist.Read(b.ToArray())["CFBundleIdentifier"] == "com.example.binary"); return Task.CompletedTask; });
await Test("Fragmented prompts / repeated 2FA / ANSI / status204", () => { var p = new LoginPrompts(); Assert(p.Consume("\u001b[31mEnter ema").Count == 0); Assert(p.Consume("il:").Single() == "email"); Assert(p.Consume("Enter password:").Single() == "password"); Assert(p.Consume("Enter 2FA code:").Single() == "code"); Assert(p.Consume("Enter 2FA code: status=204").Single() == "code"); Assert(p.Status204); return Task.CompletedTask; });
await Test("Progress / installer error with zero exit", () => { var p = new TransferParser(); p.Consume("Install: Test (", true); Assert(p.Fraction == null); p.Consume("42%)\rERROR: failed", true); Assert(p.Fraction == .42 && p.Error); var d = new TransferParser(); d.Consume("PROGRESS:101\rPROGRESS:25", false); Assert(d.Fraction == .25); return Task.CompletedTask; });
await Test("History kinds / Unicode / date / dedup", () => { var rows = Backend.ParseApps("apps=[{\"id\":123,\"name\":\"Тест\",\"kind\":\"iOS App\",\"purchaseDate\":\"2024-02-03T00:00:00\"},{\"id\":124,\"name\":\"Song\",\"kind\":\"Song\"}]", true); Assert(rows.Count == 1 && rows[0].PurchaseDate == "03.02.2024"); Assert(Backend.NormalizeDate("Jan 2, 2023") == "02.01.2023"); return Task.CompletedTask; });
await Test("DPAPI and session absent-file restore / passphrase isolation", () => { var s = new Storage(Path.Combine(root, "storage")); var a = s.Passphrase(); s.Snapshot("a"); s.Apply([]); var b = s.Passphrase(); Assert(a != b); File.WriteAllText(Path.Combine(s.Active, "cookies"), "test-only"); s.Restore("a"); Assert(s.Passphrase() == a && !File.Exists(Path.Combine(s.Active, "cookies"))); Assert(!Encoding.UTF8.GetString(File.ReadAllBytes(s.PathFor("a.vault"))).Contains(a)); return Task.CompletedTask; });
await Test("Import/export byte equality and persistent index", async () => { var s = new Storage(Path.Combine(root, "library")); s.State.Settings.DownloadDirectory = Path.Combine(root, "downloads"); var lib = new Library(s, inspector); var e = await lib.Import(valid); var folder = Path.Combine(root, "export"); Directory.CreateDirectory(folder); lib.Export([e], folder); Assert(SHA256.HashData(File.ReadAllBytes(valid)).SequenceEqual(SHA256.HashData(File.ReadAllBytes(Path.Combine(folder, Path.GetFileName(e.Path)))))); Assert(new Storage(s.Root).State.Library.Count == 1); });
var runner = new ProcessRunner();
var exe = Environment.ProcessPath!;
await Test("Concurrent stdout/stderr drain", async () => { var r = await runner.RunAsync(exe, ["--child", "pipes"], root, TimeSpan.FromSeconds(10)); Assert(r.Success && r.Output.Length == 200000); });
await Test("Timeout owned process", async () => { var r = await runner.RunAsync(exe, ["--child", "wait"], root, TimeSpan.FromMilliseconds(200)); Assert(r.TimedOut && !r.Success); });
await Test("Cancellation owned process", async () => { using var c = new CancellationTokenSource(200); var r = await runner.RunAsync(exe, ["--child", "wait"], root, TimeSpan.FromSeconds(10), c.Token); Assert(r.Cancelled && !r.Success); });
await Test("Fragmented redirected stdin", async () => { var p = new LoginPrompts(); var r = await runner.RunAsync(exe, ["--child", "prompt"], root, TimeSpan.FromSeconds(10), consume: async (chunk, input) => { if (p.Consume(chunk).Contains("email")) { await input.WriteLineAsync("fixture"); await input.FlushAsync(); } }); Assert(r.Success && r.Output.Contains("fixture")); });
await Test("Native ConPTY TTY and prompt input", async () => { var parser = new LoginPrompts(); int sent = 0; var result = await runner.RunAsync(exe, ["auth", "login", "--fixture"], root, TimeSpan.FromSeconds(10), consume: async (chunk, input) => { foreach (var prompt in parser.Consume(chunk)) { sent++; await input.WriteLineAsync("fixture"); await input.FlushAsync(); } }, capture: true); Assert(result.Success && sent == 3, "ConPTY prompts/input failed: " + result.ExitCode + " " + result.Output); });
await Test("Driver classification ambiguity matrix", () => { var ok = new IPA_Manager.Domain.ProcessResult(0, false, false, ""); Assert(Devices.ClassifyEmpty(ok, -1, false).State == IPA_Manager.Domain.DeviceCapability.CommunicationError); Assert(Devices.ClassifyEmpty(ok, 1, false).State == IPA_Manager.Domain.DeviceCapability.CommunicationError); Assert(Devices.ClassifyEmpty(ok, 4, false).State == IPA_Manager.Domain.DeviceCapability.NoDevice); Assert(Devices.ClassifyEmpty(ok, 1060, false).State == IPA_Manager.Domain.DeviceCapability.MissingAppleComponents); Assert(Devices.ClassifyEmpty(ok with { ExitCode = 1 }, 1060, false).State == IPA_Manager.Domain.DeviceCapability.CommunicationError); return Task.CompletedTask; });
await Test("Original unkeyed session preserves empty passphrase", () => { var s = new Storage(Path.Combine(root, "unkeyed")); File.WriteAllBytes(Path.Combine(s.Active, "account"), [2, 0, 0]); Assert(s.Passphrase() == ""); return Task.CompletedTask; });
var original = Path.GetFullPath(Path.Combine(AppContext.BaseDirectory, "../../../../../vendor/windows_amd64/ipatool-cpp-windows-amd64.exe"));
if (File.Exists(original)) await Test("Real CLI private USERPROFILE isolation (auth info only)", async () => { var home = Path.Combine(root, "original-home"); Directory.CreateDirectory(Path.Combine(home, ".ipatool")); var empty = await runner.RunAsync(original, ["auth", "info"], home, TimeSpan.FromSeconds(15)); File.WriteAllText(Path.Combine(home, ".ipatool", "account"), "{fixture}"); var invalid = await runner.RunAsync(original, ["auth", "info"], home, TimeSpan.FromSeconds(15)); Assert(!empty.Success && !invalid.Success && empty.Output != invalid.Output, "CLI did not distinguish isolated account file"); });
await Test("History incremental anchor and full fallback", async () =>
{
    var s = new Storage(Path.Combine(root, "history-fallback"));
    s.State.Current = "one";
    s.State.Accounts = [new("one", "a@example.invalid")];
    var calls = 0;
    var fixture = new IPA_Manager.Tests.FixtureRunner(a => { if (a[0] == "auth") return new(0,false,false,"email=a@example.invalid"); calls++; return new(0, false, false, a.Contains("--since-year") ? "apps=[]" : "apps=[{\"id\":1,\"name\":\"Retained\",\"kind\":\"iOS App\",\"purchaseDate\":\"2025-01-01\"},{\"id\":2,\"name\":\"New\",\"kind\":\"iOS App\",\"purchaseDate\":\"2026-01-01\"}]"); });
    var backend = new Backend(s, fixture);
    var rows = await backend.Purchases(false, [new("1", "Retained", "iOS App", "01.01.2025")], default);
    Assert(calls == 2 && rows.Count == 2 && fixture.Calls.Last().Contains("--all"));
});
await Test("Failed history preserves caller cache", async () =>
{
    var s = new Storage(Path.Combine(root, "history-failure"));
    s.State.Current = "one";
    s.State.Accounts = [new("one", "a@example.invalid")];
    var cached = new List<IPA_Manager.Domain.StoreApp> { new("1", "Retained", "iOS App", "01.01.2025") };
    var backend = new Backend(s, new IPA_Manager.Tests.FixtureRunner(a => a[0] == "auth" ? new(0,false,false,"email=a@example.invalid") : new(1, false, false, "offline")));
    try
    {
        await backend.Purchases(false, cached, default);
        throw new Exception("accepted failure");
    }
    catch (InvalidOperationException) { Assert(cached.Count == 1 && cached[0].Name == "Retained"); }
});
await Test("Failed login restores active files and passphrase", async () =>
{
    var s = new Storage(Path.Combine(root, "login-rollback"));
    var pass = s.Passphrase();
    File.WriteAllBytes(Path.Combine(s.Active, "account"), [2, 4, 6]);
    var before = s.Capture();
    s.State.Current = "previous";
    var backend = new Backend(s, new IPA_Manager.Tests.FixtureRunner(_ => { File.WriteAllBytes(Path.Combine(s.Active, "account"), [9, 9]); return new(1, false, false, ""); }));
    var auth = new Authentication(s, backend);
    try
    {
        await auth.Login("fixture@example.invalid", "fixture", () => Task.FromResult("fixture"), default);
        throw new Exception("accepted");
    }
    catch (InvalidOperationException) { Assert(s.State.Current == "previous" && s.Passphrase() == pass && s.Capture()["account"].SequenceEqual(before["account"])); }
});
await Test("Identity mismatch rolls login back", async () =>
{
    var s = new Storage(Path.Combine(root, "identity-rollback"));
    var pass = s.Passphrase();
    var backend = new Backend(s, new IPA_Manager.Tests.FixtureRunner(a => new(0, false, false, a[1] == "info" ? "email=wrong@example.invalid" : "")));
    var auth = new Authentication(s, backend);
    try
    {
        await auth.Login("fixture@example.invalid", "fixture", () => Task.FromResult("fixture"), default);
        throw new Exception("accepted");
    }
    catch (InvalidDataException) { Assert(!auth.Verified && s.State.Accounts.Count == 0 && s.Passphrase() == pass); }
});
await Test("ConPTY timeout", async () => { var result = await runner.RunAsync(exe, ["auth", "login", "--fixture-wait"], root, TimeSpan.FromMilliseconds(250), capture: false); Assert(result.TimedOut && !result.Success); });
await Test("ConPTY cancellation", async () => { using var c = new CancellationTokenSource(250); var result = await runner.RunAsync(exe, ["auth", "login", "--fixture-wait"], root, TimeSpan.FromSeconds(10), c.Token, capture: false); Assert(result.Cancelled && !result.Success); });
await Test("Corrupt state is preserved until explicit recovery", () => { var folder = Path.Combine(root, "corrupt-state"); Directory.CreateDirectory(folder); var path = Path.Combine(folder, "state.json"); File.WriteAllText(path, "{broken fixture}"); var s = new Storage(folder); Assert(s.LoadError != null); try { s.Save(); throw new Exception("silently replaced"); } catch (InvalidDataException) { } Assert(File.ReadAllText(path) == "{broken fixture}"); var backup = s.RecoverToDefault(); Assert(File.ReadAllText(backup) == "{broken fixture}" && s.LoadError == null); return Task.CompletedTask; });
await Test("Export collision preserves existing bytes", async () => { var s = new Storage(Path.Combine(root, "collision")); s.State.Settings.DownloadDirectory = Path.Combine(root, "collision-downloads"); var library = new Library(s, inspector); var entry = await library.Import(valid); var destination = Path.Combine(root, "collision-export"); Directory.CreateDirectory(destination); var path = Path.Combine(destination, Path.GetFileName(entry.Path)); File.WriteAllText(path, "preserve"); try { library.Export([entry], destination); throw new Exception("overwritten"); } catch (IOException) { Assert(File.ReadAllText(path) == "preserve"); } });
await Test("Revoke failure retains saved accounts", async () => { var s = new Storage(Path.Combine(root, "logout-failure")); s.State.Current = "one"; s.State.Accounts = [new("one", "fixture@example.invalid")]; s.Snapshot("one"); var auth = new Authentication(s, new Backend(s, new IPA_Manager.Tests.FixtureRunner(_ => new(1, false, false, "fixture failure")))); try { await auth.LogoutAll(default); throw new Exception("accepted"); } catch (InvalidOperationException) { Assert(s.State.Current == "one" && s.State.Accounts.Count == 1 && File.Exists(s.PathFor("one.vault"))); } });
await Test("ConPTY bounded capture drains after overflow", async () => { try { await runner.RunAsync(exe, ["auth", "login", "--fixture-big"], root, TimeSpan.FromSeconds(10)); throw new Exception("unbounded output accepted"); } catch (InvalidDataException) { } });
Console.WriteLine($"RESULT {passed} passed, {failures.Count} failed");
Environment.ExitCode = failures.Count == 0 ? 0 : 1;

internal static class NativeProbe
{
    [System.Runtime.InteropServices.DllImport("kernel32.dll")] internal static extern IntPtr GetStdHandle(int id); [System.Runtime.InteropServices.DllImport("kernel32.dll", SetLastError = true)] internal static extern bool GetConsoleMode(IntPtr handle, out uint mode);
}
