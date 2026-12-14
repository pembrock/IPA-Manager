using System.ComponentModel;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using IPA_Manager.Domain;
using Microsoft.Win32.SafeHandles;
namespace IPA_Manager.Infrastructure;
// Original Windows CLI prompts require a TTY. No shell or modified backend.
internal static class ConPty
{
    public static async Task<ProcessResult> RunAsync(ProcessStartInfo info, TimeSpan timeout, CancellationToken token, Func<string, StreamWriter, Task>? consume, bool capture)
    {
        if (!CreatePipe(out var inputRead, out var inputWrite, IntPtr.Zero, 0))
            throw new Win32Exception();
        if (!CreatePipe(out var outputRead, out var outputWrite, IntPtr.Zero, 0))
        {
            inputRead.Dispose();
            inputWrite.Dispose();
            throw new Win32Exception();
        }
        IntPtr console = IntPtr.Zero, attributes = IntPtr.Zero, environment = IntPtr.Zero, handles = IntPtr.Zero;
        ProcessInfo pi = default;
        bool started = false;
        using var inputHandle = inputWrite;
        using var outputHandle = outputRead;
        using var job = new ProcessJob();
        try
        {
            int hr = CreatePseudoConsole(new()
            {
                X = 120,
                Y = 30
            }, inputRead, outputWrite, 0, out console);
            inputRead.Dispose();
            if (hr != 0)
                Marshal.ThrowExceptionForHR(hr);
            nuint size = 0;
            InitializeProcThreadAttributeList(IntPtr.Zero, 2, 0, ref size);
            attributes = Marshal.AllocHGlobal(checked((int)size));
            if (!InitializeProcThreadAttributeList(attributes, 2, 0, ref size))
                throw new Win32Exception();
            if (!UpdateProcThreadAttribute(attributes, 0, (nuint)0x20016, console, (nuint)IntPtr.Size, IntPtr.Zero, IntPtr.Zero))
                throw new Win32Exception();
            // Preserve exact JSON/progress bytes on stdout/stderr while stdin remains a real console.
            if (!SetHandleInformation(outputWrite, 1, 1))
                throw new Win32Exception();
            handles = Marshal.AllocHGlobal(IntPtr.Size);
            Marshal.WriteIntPtr(handles, outputWrite.DangerousGetHandle());
            if (!UpdateProcThreadAttribute(attributes, 0, (nuint)0x20002, handles, (nuint)IntPtr.Size, IntPtr.Zero, IntPtr.Zero))
                throw new Win32Exception();
            var startup = new StartupEx { Info = new() { Size = Marshal.SizeOf<StartupEx>(), Flags = 0x100, Output = outputWrite.DangerousGetHandle(), Error = outputWrite.DangerousGetHandle() }, Attributes = attributes };
            string env = string.Join('\0', info.Environment.OrderBy(x => x.Key, StringComparer.OrdinalIgnoreCase).Where(x => x.Value != null).Select(x => x.Key + "=" + x.Value)) + "\0\0";
            environment = Marshal.StringToHGlobalUni(env);
            var command = new StringBuilder(Quote(info.FileName) + " " + string.Join(" ", info.ArgumentList.Select(Quote)));
            if (!CreateProcess(null, command, IntPtr.Zero, IntPtr.Zero, true, 0x00080000 | 0x00000400 | 0x00000004, environment, info.WorkingDirectory, ref startup, out pi))
                throw new Win32Exception();
            started = true;
            outputWrite.Dispose();
            using var process = Process.GetProcessById((int)pi.ProcessId);
            job.Assign(process);
            ResumeThread(pi.Thread);
            using var inputStream = new FileStream(inputWrite, FileAccess.Write, 4096, false);
            using var input = new StreamWriter(inputStream, new UTF8Encoding(false)) { AutoFlush = true, NewLine = "\r" };
            using var outputStream = new FileStream(outputRead, FileAccess.Read, 4096, false);
            using var output = new StreamReader(outputStream, Encoding.UTF8, false, 4096);
            using var deadline = new CancellationTokenSource(timeout);
            using var linked = CancellationTokenSource.CreateLinkedTokenSource(token, deadline.Token);
            using var registration = linked.Token.Register(job.Kill);
            var buffer = new StringBuilder();
            Exception? outputFailure = null;
            async Task Drain()
            {
                try
                {
                    var chars = new char[2048];
                    int n;
                    while ((n = await output.ReadAsync(chars)) > 0)
                    {
                        var chunk = new string(chars, 0, n);
                        if (outputFailure != null)
                            continue;
                        try
                        {
                            if (capture)
                            {
                                if (buffer.Length + n > 16 * 1024 * 1024)
                                    throw new InvalidDataException("Ответ backend слишком велик.");
                                buffer.Append(chunk);
                            }
                            if (consume != null && !linked.IsCancellationRequested)
                            {
                                try
                                {
                                    await consume(chunk, input).WaitAsync(linked.Token);
                                }
                                catch (OperationCanceledException) when (linked.IsCancellationRequested) { }
                            }
                        }
                        catch (Exception ex) { outputFailure = ex; job.Kill(); }
                    }
                }
                catch (IOException) when (process.HasExited) { }
                catch { job.Kill(); throw; }
            }
            var drain = Drain();
            try
            {
                await process.WaitForExitAsync();
            }
            finally { ClosePseudoConsole(console); console = IntPtr.Zero; }
            try
            {
                await drain;
            }
            catch (OperationCanceledException) when (linked.IsCancellationRequested) { }
            if (outputFailure != null)
                throw outputFailure;
            return new(process.ExitCode, token.IsCancellationRequested, deadline.IsCancellationRequested, buffer.ToString());
        }
        finally
        {
            if (console != IntPtr.Zero)
                ClosePseudoConsole(console);
            if (started)
            {
                TerminateProcess(pi.Process, 1);
                CloseHandle(pi.Process);
                CloseHandle(pi.Thread);
            }
            if (environment != IntPtr.Zero)
                Marshal.FreeHGlobal(environment);
            if (handles != IntPtr.Zero)
                Marshal.FreeHGlobal(handles);
            if (attributes != IntPtr.Zero)
            {
                DeleteProcThreadAttributeList(attributes);
                Marshal.FreeHGlobal(attributes);
            }
            inputRead.Dispose();
            outputWrite.Dispose();
        }
    }
    internal static string Quote(string text)
    {
        if (text.Length > 0 && !text.Any(c => char.IsWhiteSpace(c) || c == '"'))
            return text;
        var result = new StringBuilder("\"");
        int slashes = 0;
        foreach (char c in text)
        {
            if (c == '\\')
            {
                slashes++;
                continue;
            }
            if (c == '"')
                result.Append('\\', slashes * 2 + 1);
            else
                result.Append('\\', slashes);
            result.Append(c);
            slashes = 0;
        }
        result.Append('\\', slashes * 2);
        return result.Append('"').ToString();
    }
    [StructLayout(LayoutKind.Sequential)]
    private struct Coord
    {
        public short X, Y;
    }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct Startup
    {
        public int Size; public string? Reserved, Desktop, Title; public int X, Y, Width, Height, XChars, YChars, Fill, Flags; public short Show, Reserved2; public IntPtr ReservedPtr, Input, Output, Error;
    }
    [StructLayout(LayoutKind.Sequential)]
    private struct StartupEx
    {
        public Startup Info; public IntPtr Attributes;
    }
    [StructLayout(LayoutKind.Sequential)]
    private struct ProcessInfo
    {
        public IntPtr Process, Thread; public uint ProcessId, ThreadId;
    }
    [DllImport("kernel32.dll", SetLastError = true)] private static extern bool CreatePipe(out SafeFileHandle read, out SafeFileHandle write, IntPtr attributes, int size);
    [DllImport("kernel32.dll")] private static extern int CreatePseudoConsole(Coord size, SafeFileHandle input, SafeFileHandle output, uint flags, out IntPtr console);
    [DllImport("kernel32.dll")] private static extern void ClosePseudoConsole(IntPtr console);
    [DllImport("kernel32.dll", SetLastError = true)] private static extern bool InitializeProcThreadAttributeList(IntPtr list, int count, int flags, ref nuint size);
    [DllImport("kernel32.dll", SetLastError = true)] private static extern bool UpdateProcThreadAttribute(IntPtr list, uint flags, nuint attribute, IntPtr value, nuint size, IntPtr previous, IntPtr returned);
    [DllImport("kernel32.dll")] private static extern void DeleteProcThreadAttributeList(IntPtr list);
    [DllImport("kernel32.dll", EntryPoint = "CreateProcessW", CharSet = CharSet.Unicode, SetLastError = true)] private static extern bool CreateProcess(string? app, StringBuilder command, IntPtr processAttributes, IntPtr threadAttributes, bool inherit, uint flags, IntPtr environment, string cwd, ref StartupEx startup, out ProcessInfo info);
    [DllImport("kernel32.dll")] private static extern uint ResumeThread(IntPtr thread);
    [DllImport("kernel32.dll")] private static extern bool CloseHandle(IntPtr handle);
    [DllImport("kernel32.dll", SetLastError = true)] private static extern bool SetHandleInformation(SafeFileHandle handle, uint mask, uint flags);
    [DllImport("kernel32.dll")] private static extern bool TerminateProcess(IntPtr process, uint exitCode);
}

