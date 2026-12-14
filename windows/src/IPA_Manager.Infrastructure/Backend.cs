using System.Text.Json;
using System.Text.RegularExpressions;
using IPA_Manager.Application;
using IPA_Manager.Domain;
namespace IPA_Manager.Infrastructure;

public sealed class Backend(Storage storage, IProcessRunner runner)
{
    public string Tools { get; } = System.IO.Path.Combine(AppContext.BaseDirectory, "Backend");
    public Task<ProcessResult> Tool(string tool, IEnumerable<string> args, CancellationToken token = default, Func<string, StreamWriter, Task>? consume = null, bool capture = true, int seconds = 120) => runner.RunAsync(System.IO.Path.Combine(Tools, tool + ".exe"), args, storage.Home, TimeSpan.FromSeconds(seconds), token, consume, capture);
    public Func<CancellationToken, Task<string>>? CodePrompt
    {
        get; set;
    }
    public async Task<ProcessResult> Command(IEnumerable<string> args, CancellationToken token = default, Func<string, StreamWriter, Task>? consume = null, bool capture = true, int seconds = 120)
    {
        var arguments = args.ToArray();
        var parser = new LoginPrompts();
        if (arguments[0] != "auth" || arguments[1] == "revoke")
            await VerifyOwner(token);
        var secrets = new List<string>();
        bool login = arguments.Length > 1 && arguments[0] == "auth" && arguments[1] == "login";
        async Task Output(string chunk, StreamWriter input)
        {
            if (consume != null)
                await consume(chunk, input);
            if (!login)
                foreach (var prompt in parser.Consume(chunk))
                {
                    if (prompt != "code")
                        throw new InvalidOperationException("Откройте настройки и выполните повторный вход в Apple Account.");
                    if (CodePrompt == null)
                        throw new InvalidOperationException("Требуется повторный вход с кодом 2FA.");
                    var code = await CodePrompt(token);
                    secrets.Add(code);
                    await input.WriteLineAsync(code);
                    await input.FlushAsync();
                }
        }
        var result = await Tool("ipatool-cpp-windows-amd64", arguments.Concat(["--keychain-passphrase", storage.Passphrase()]), token, Output, capture, seconds);
        var output = ProcessRunner.CleanAnsi(result.Output);
        foreach (var secret in secrets.Where(s => s.Length > 0))
            output = output.Replace(secret, "[redacted]", StringComparison.Ordinal);
        return result with
        {
            Output = output
        };
    }
    public static void Require(ProcessResult result)
    {
        if (result.Cancelled)
            throw new OperationCanceledException();
        if (result.TimedOut)
            throw new TimeoutException("Время ожидания backend истекло.");
        if (!result.Success)
            throw new InvalidOperationException($"Backend завершился с кодом {result.ExitCode}. " + ProcessRunner.Safe(result.Output));
    }
    public async Task VerifyOwner(CancellationToken token)
    {
        var account = storage.State.Accounts.SingleOrDefault(a => a.Id == storage.State.Current);
        if (account == null)
            throw new InvalidOperationException("Выполните вход в Apple Account.");
        if (!account.Label.Equals(await Identity(token), StringComparison.OrdinalIgnoreCase))
            throw new InvalidDataException("Сессия относится к другому аккаунту.");
    }

    private static readonly HashSet<string> Excluded = new(StringComparer.OrdinalIgnoreCase)
    {
        "TopUp", "Subscription", "In-App Purchase", "Ringtone", "Book",
        "Playlist", "Song", "Video", "Movie", "Movie (HD)"
    };
    public static bool IncludeKind(string? kind) => !Excluded.Contains(kind?.Trim() ?? "");

    public async Task<string> Identity(CancellationToken token = default)
    {
        var result = await Command(["auth", "info"], token, seconds: 15);
        Require(result);
        var m = Regex.Match(result.Output, @"[\w.+-]+@[\w.-]+\.[A-Za-z]{2,}");
        if (!m.Success)
            throw new InvalidDataException("Backend не подтвердил Apple Account.");
        var region = Regex.Match(result.Output, """(?i)(?:^|\s)storefront\s*[=:]\s*"?([a-z0-9,-]+)"?(?=\s|$)""");
        if (region.Success)
            Storage.Atomic(Path.Combine(storage.Active, "storefront"), System.Text.Encoding.UTF8.GetBytes(region.Groups[1].Value));
        return m.Value;
    }
    public async Task<List<StoreApp>> Purchases(bool full, List<StoreApp> cached, CancellationToken token)
    {
        async Task<List<StoreApp>> Fetch(string[] args)
        {
            var r = await Command(args, token, seconds: 600);
            Require(r);
            return ParseApps(r.Output, true);
        }
        List<StoreApp>? fetched = null;
        var eligible = cached.Where(a => IncludeKind(a.Kind)).ToList();
        var anchor = eligible.OrderByDescending(a => a.Date).FirstOrDefault();
        if (!full && anchor != null && anchor.Date.Year >= 2008 && anchor.Date.Year <= DateTime.Now.Year && eligible.All(a => a.Kind != ""))
        {
            try
            {
                var incremental = await Fetch(["list-purchases", "--since-year", anchor.Date.Year.ToString()]);
                if (incremental.Any(a => a.Id == anchor.Id))
                    fetched = incremental;
            }
            catch (OperationCanceledException) { throw; }
            catch { }
        }
        fetched ??= await Fetch(["list-purchases", "--all"]);
        return fetched.Concat(eligible).DistinctBy(a => a.Id).OrderBy(a => a.Name, StringComparer.CurrentCultureIgnoreCase).ToList();
    }
    public static JsonElement Json(string output, string marker)
    {
        int at = marker.Length == 0 ? -1 : output.LastIndexOf(marker, StringComparison.Ordinal);
        if (at >= 0)
            output = output[(at + marker.Length)..];
        int start = output.IndexOfAny(['[', '{']);
        if (start < 0)
            throw new InvalidDataException("Не распознан ответ backend.");
        var reader = new Utf8JsonReader(System.Text.Encoding.UTF8.GetBytes(output[start..]));
        return JsonDocument.ParseValue(ref reader).RootElement.Clone();
    }
    public static List<StoreApp> ParseApps(string output, bool purchases = false)
    {
        var json = Json(output, "apps=");
        if (json.ValueKind == JsonValueKind.Object)
            json = json.GetProperty("apps");
        var result = new List<StoreApp>();
        foreach (var row in json.EnumerateArray())
        {
            string Get(string key) => row.TryGetProperty(key, out var p) ? p.ToString() : "";
            var id = Get("id");
            var kind = Get("kind").Trim();
            if (string.IsNullOrWhiteSpace(id) || (purchases && !IncludeKind(kind)))
                continue;
            var date = NormalizeDate(Get("purchaseDate"));
            result.Add(new(id, Regex.Replace(Get("name"), @"[\r\n]+", " ").Trim(), kind, date));
        }
        return result.DistinctBy(a => a.Id).ToList();
    }
    public static string NormalizeDate(string text)
    {
        var iso = Regex.Match(text, @"^(\d{4})-(\d{2})-(\d{2})");
        if (iso.Success)
            return $"{iso.Groups[3]}.{iso.Groups[2]}.{iso.Groups[1]}";
        if (DateTime.TryParse(text, System.Globalization.CultureInfo.GetCultureInfo("en-US"), System.Globalization.DateTimeStyles.None, out var date))
            return date.ToString("dd.MM.yyyy");
        return text;
    }
    public async Task<List<string>> Versions(string id, CancellationToken token)
    {
        var r = await Command(["list-versions", "-i", id], token);
        Require(r);
        var m = Regex.Match(r.Output, @"externalVersionIdentifiers\s*[=:]\s*(\[[\s\S]*?\])");
        var j = m.Success ? Json(m.Groups[1].Value, "") : Json(r.Output, "");
        if (j.ValueKind == JsonValueKind.Object)
            j = j.GetProperty("externalVersionIdentifiers");
        var list = j.EnumerateArray().Select(x => x.ToString()).Where(x => Regex.IsMatch(x, @"^\d+$")).Distinct().ToList();
        if (list.Count == 0)
            throw new InvalidDataException("Нет доступных externalVersionId.");
        return list;
    }
}
public sealed class Authentication(Storage storage, Backend backend)
{
    public bool Verified
    {
        get; private set;
    }
    private void BeginJournal() => Storage.Atomic(storage.PathFor("rollback.vault"), Dpapi.Protect(JsonSerializer.SerializeToUtf8Bytes(storage.Capture())));
    private void Rollback()
    {
        var path = storage.PathFor("rollback.vault");
        if (File.Exists(path))
        {
            storage.Apply(JsonSerializer.Deserialize<Dictionary<string, byte[]>>(Dpapi.Unprotect(File.ReadAllBytes(path)))!);
            File.Delete(path);
        }
    }
    private void Commit()
    {
        var p = storage.PathFor("rollback.vault");
        if (File.Exists(p))
            File.Delete(p);
    }
    public async Task Restore(CancellationToken token = default)
    {
        Rollback();
        Verified = false;
        if (storage.State.Current.Length == 0)
            return;
        BeginJournal();
        try
        {
            storage.Restore(storage.State.Current);
            await backend.VerifyOwner(token);
            storage.Snapshot(storage.State.Current);
            Commit();
            Verified = true;
        }
        catch { Rollback(); throw; }
    }
    public async Task Login(string email, string password, Func<Task<string>> code, CancellationToken token)
    {
        if (Verified)
        {
            await backend.VerifyOwner(token);
            storage.Snapshot(storage.State.Current);
        }
        BeginJournal();
        var previous = storage.State.Current;
        var parser = new LoginPrompts();
        try
        {
            storage.Apply([]);
            var r = await backend.Command(["auth", "login"], token, async (chunk, input) => { foreach (var prompt in parser.Consume(chunk)) { var value = prompt switch { "email" => email, "password" => password, _ => await code() }; await input.WriteLineAsync(value); await input.FlushAsync(); } }, false);
            Backend.Require(r);
            if (parser.Status204)
                throw new InvalidOperationException("Apple отклонил вход (status=204).");
            var identity = await backend.Identity(token);
            if (!identity.Equals(email, StringComparison.OrdinalIgnoreCase))
                throw new InvalidDataException("Получена другая учётная запись.");
            var account = storage.State.Accounts.FirstOrDefault(a => a.Label.Equals(identity, StringComparison.OrdinalIgnoreCase)) ?? new AccountRef(Guid.NewGuid().ToString("N"), identity);
            if (!storage.State.Accounts.Contains(account))
                storage.State.Accounts.Add(account);
            Storage.Atomic(System.IO.Path.Combine(storage.Active, "login"), "1"u8.ToArray());
            storage.Snapshot(account.Id);
            storage.State.Current = account.Id;
            storage.Save();
            Commit();
            Verified = true;
        }
        catch { Rollback(); storage.State.Current = previous; throw; }
    }
    public async Task Switch(string id, CancellationToken token)
    {
        if (Verified)
        {
            await backend.VerifyOwner(token);
            storage.Snapshot(storage.State.Current);
        }
        BeginJournal();
        var previous = storage.State.Current;
        try
        {
            storage.Restore(id);
            var identity = await backend.Identity(token);
            if (!identity.Equals(storage.State.Accounts.Single(a => a.Id == id).Label, StringComparison.OrdinalIgnoreCase))
                throw new InvalidDataException("Идентификатор сессии не совпадает.");
            storage.Snapshot(id);
            storage.State.Current = id;
            storage.Save();
            Commit();
            Verified = true;
        }
        catch { Rollback(); storage.State.Current = previous; throw; }
    }
    public async Task Logout(CancellationToken token)
    {
        Backend.Require(await backend.Command(["auth", "revoke"], token, capture: false));
        var id = storage.State.Current;
        storage.Apply([]);
        storage.State.Accounts.RemoveAll(a => a.Id == id);
        storage.State.Current = "";
        storage.Save();
        if (File.Exists(storage.PathFor(id + ".vault")))
            File.Delete(storage.PathFor(id + ".vault"));
        Verified = false;
    }
    public void RemoveInactive(string id)
    {
        if (id == storage.State.Current)
            throw new InvalidOperationException("Для текущего аккаунта используйте «Выйти».");
        var path = storage.PathFor(id + ".vault");
        if (File.Exists(path))
            File.Delete(path);
        storage.State.Accounts.RemoveAll(a => a.Id == id);
        storage.Save();
    }
    public async Task LogoutAll(CancellationToken token)
    {
        if (storage.State.Current.Length > 0)
            await Logout(token);
        foreach (var account in storage.State.Accounts.ToArray())
            RemoveInactive(account.Id);
    }
    public void Import(string folder, string label)
    {
        var files = Storage.SessionFiles.Where(n => File.Exists(System.IO.Path.Combine(folder, n))).ToDictionary(n => n, n => File.ReadAllBytes(System.IO.Path.Combine(folder, n)));
        if (!files.ContainsKey("account"))
            throw new InvalidDataException("Файл account не найден.");
        var account = new AccountRef(Guid.NewGuid().ToString("N"), label);
        Storage.Atomic(storage.PathFor(account.Id + ".vault"), Dpapi.Protect(JsonSerializer.SerializeToUtf8Bytes(files)));
        storage.State.Accounts.Add(account);
        storage.Save();
    }
}
