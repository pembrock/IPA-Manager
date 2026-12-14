using IPA_Manager.Domain;
namespace IPA_Manager.Application;

public interface IIpaInspector
{
    Task<IpaEntry> InspectAsync(string path, CancellationToken token = default);
}
public interface IProcessRunner
{
    Task<ProcessResult> RunAsync(string exe, IEnumerable<string> args, string home, TimeSpan timeout, CancellationToken token = default, Func<string, StreamWriter, Task>? consume = null, bool capture = true);
}
public sealed class OperationGate
{
    private readonly SemaphoreSlim semaphore = new(1); public async Task<IDisposable> EnterAsync(CancellationToken token = default)
    {
        if (!await semaphore.WaitAsync(0, token))
            throw new InvalidOperationException("Другая операция ещё выполняется.");
        return new Lease(semaphore);
    }
    private sealed class Lease(SemaphoreSlim semaphore) : IDisposable
    {
        public void Dispose() => semaphore.Release();
    }
}
