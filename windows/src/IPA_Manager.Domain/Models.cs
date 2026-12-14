namespace IPA_Manager.Domain;

public record StoreApp(string Id, string Name, string Kind = "", string PurchaseDate = "")
{
    public DateTime Date => DateTime.TryParseExact(PurchaseDate, "dd.MM.yyyy", null, System.Globalization.DateTimeStyles.None, out var d) ? d : DateTime.MinValue;
}
public record IpaEntry(string Path, string Name, string BundleId, string Version, string MinimumOS, long SizeBytes)
{
    public string Size => $"{SizeBytes / 1048576d:F1} MB";
}
public record Device(string Id, string Name, string OS, bool Network)
{
    public override string ToString() => $"{Name} · iOS {OS} · {(Network ? "Wi-Fi" : "USB")}";
}
public enum DeviceCapability
{
    Ready, MissingAppleComponents, NoDevice, UntrustedOrUnpaired, CommunicationError
}
public record CapabilityResult(DeviceCapability State, IReadOnlyList<Device> Devices, string Reason = "");
public record AccountRef(string Id, string Label)
{
    public override string ToString() => Label;
}
public class Preferences
{
    public bool ReauthConsent
    {
        get; set;
    }
    public string Language { get; set; } = "ru"; public string Appearance { get; set; } = "system"; public bool InstallerOnly
    {
        get; set;
    }
    public bool FirstRun { get; set; } = true; public string DownloadDirectory { get; set; } = System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "Downloads", "IPA Manager"); public string SelectedDevice { get; set; } = "";
}
public class SavedState
{
    public Dictionary<string, List<string>> Ledger { get; set; } = [];
    public int Schema { get; set; } = 1; public Preferences Settings { get; set; } = new(); public List<IpaEntry> Library { get; set; } = []; public List<AccountRef> Accounts { get; set; } = []; public string Current { get; set; } = ""; public Dictionary<string, List<StoreApp>> Histories { get; set; } = []; public Dictionary<string, DateTime> Refreshed { get; set; } = [];
}
public record ProcessResult(int ExitCode, bool Cancelled, bool TimedOut, string Output)
{
    public bool Success => ExitCode == 0 && !Cancelled && !TimedOut;
}
