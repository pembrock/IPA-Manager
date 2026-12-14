using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using IPA_Manager.Domain;
namespace IPA_Manager.Infrastructure;

public sealed class Devices(Backend backend)
{
    public async Task<CapabilityResult> Check(bool network, CancellationToken token)
    {
        var service = ServiceStatus();
        bool mux = false;
        try
        {
            using var socket = new TcpClient();
            await socket.ConnectAsync("127.0.0.1", 27015, token).AsTask().WaitAsync(TimeSpan.FromSeconds(2), token);
            mux = true;
        }
        catch (OperationCanceledException) { throw; }
        catch { }
        ProcessResult result;
        try
        {
            result = await backend.Tool("idevice_id", [network ? "-n" : "-l"], token, seconds: 15);
        }
        catch (Exception ex) { return new(DeviceCapability.CommunicationError, [], ProcessRunner.Safe(ex.Message)); }
        if (result.Cancelled)
            throw new OperationCanceledException();
        if (result.TimedOut)
            return new(DeviceCapability.CommunicationError, [], "Утилита не ответила. Проверьте службу Apple и повторите проверку.");
        var ids = result.Output.Split(['\r', '\n'], StringSplitOptions.RemoveEmptyEntries).Select(x => x.Trim()).Where(x => Regex.IsMatch(x, @"^[0-9A-Fa-f-]{20,}$")).Distinct().ToList();
        if (ids.Count == 0)
            return ClassifyEmpty(result, service, mux);
        var devices = new List<Device>();
        foreach (var id in ids)
        {
            var prefix = network ? new[] { "-n", "-u", id } : new[] { "-u", id };
            var name = await backend.Tool("ideviceinfo", prefix.Concat(["-k", "DeviceName"]), token, seconds: 15);
            var os = await backend.Tool("ideviceinfo", prefix.Concat(["-k", "ProductVersion"]), token, seconds: 15);
            if (!name.Success || !os.Success)
            {
                var text = name.Output + os.Output;
                if (Regex.IsMatch(text, @"(?i)(-17\b|-18\b|PASSWORD_PROTECTED|PAIRING_DIALOG_RESPONSE_PENDING|USER_DENIED_PAIRING|INVALID_HOST_ID|not paired|pairing dialog|password protected)"))
                    return new(DeviceCapability.UntrustedOrUnpaired, [], "Разблокируйте iPhone и подтвердите «Доверять этому компьютеру».");
                return new(DeviceCapability.CommunicationError, [], "iPhone найден, но данные недоступны. Разблокируйте устройство, проверьте доверие и повторите проверку.");
            }
            devices.Add(new(id, name.Output.Trim(), os.Output.Trim(), network));
        }
        return new(DeviceCapability.Ready, devices);
    }
    public static CapabilityResult ClassifyEmpty(ProcessResult result, int service, bool mux)
    {
        if (!result.Success)
            return new(DeviceCapability.CommunicationError, [], "Не удалось опросить iPhone. Проверьте службу Apple, кабель и повторите проверку.");
        if (service == 1060 && !mux)
            return new(DeviceCapability.MissingAppleComponents, [], "Служба Apple Mobile Device Service отсутствует; локальный usbmux недоступен.");
        if (service == 4 || mux)
            return new(DeviceCapability.NoDevice, [], "Подключите iPhone кабелем и разблокируйте его.");
        return new(DeviceCapability.CommunicationError, [], "Связь Apple недоступна. Проверьте службу Apple Mobile Device Service и повторите проверку.");
    }
    public async Task Install(IpaEntry ipa, Device device, bool upgrade, Func<string, StreamWriter, Task> consume, CancellationToken token)
    {
        var readiness = await Check(device.Network, token);
        if (readiness.State != DeviceCapability.Ready || !readiness.Devices.Any(d => d.Id == device.Id))
            throw new InvalidOperationException(readiness.Reason.Length > 0 ? readiness.Reason : "Выбранный iPhone отключён.");
        if (Version.TryParse(ipa.MinimumOS.Contains('.') ? ipa.MinimumOS : ipa.MinimumOS + ".0", out var min) && Version.TryParse(device.OS, out var os) && min > os)
            throw new InvalidOperationException($"Требуется iOS {min}; устройство использует {os}.");
        var help = await backend.Tool("ideviceinstaller", ["--help"], token, seconds: 15);
        Backend.Require(help);
        string verb = upgrade ? "upgrade" : "install";
        string command = help.Output.Contains("--" + verb) ? "--" + verb : help.Output.Contains(verb + " PATH") ? verb : throw new InvalidOperationException("Неизвестный синтаксис ideviceinstaller.");
        var args = new List<string>();
        if (device.Network)
            args.Add("-n");
        args.AddRange(["-u", device.Id, command, ipa.Path]);
        var parser = new TransferParser();
        var result = await backend.Tool("ideviceinstaller", args, token, async (s, w) => { parser.Consume(s, true); await consume(s, w); }, false, 900);
        Backend.Require(result);
        if (parser.Error)
            throw new InvalidOperationException("ideviceinstaller сообщил ERROR. Установка не подтверждена.");
    }
    private static int ServiceStatus()
    {
        var manager = OpenSCManager(null, null, 1);
        if (manager == IntPtr.Zero)
            return -1;
        try
        {
            var service = OpenService(manager, "Apple Mobile Device Service", 4);
            if (service == IntPtr.Zero)
                return Marshal.GetLastWin32Error();
            try
            {
                return QueryServiceStatus(service, out var s) ? s.CurrentState : -1;
            }
            finally { CloseServiceHandle(service); }
        }
        finally { CloseServiceHandle(manager); }
    }
    [StructLayout(LayoutKind.Sequential)]
    private struct Status
    {
        public int Type, CurrentState, Accepted, Win32, Specific, CheckPoint, WaitHint;
    }
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)] private static extern IntPtr OpenSCManager(string? machine, string? database, int access);
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)] private static extern IntPtr OpenService(IntPtr manager, string name, int access);
    [DllImport("advapi32.dll", SetLastError = true)] private static extern bool QueryServiceStatus(IntPtr service, out Status status);
    [DllImport("advapi32.dll")] private static extern bool CloseServiceHandle(IntPtr handle);
}

