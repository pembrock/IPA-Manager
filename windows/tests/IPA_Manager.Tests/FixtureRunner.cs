using IPA_Manager.Application;
using IPA_Manager.Domain;
namespace IPA_Manager.Tests;
// Test-only process adapter. Never referenced by the Windows application.
internal sealed class FixtureRunner(Func<string[], ProcessResult> run) : IProcessRunner
{
    public List<string[]> Calls { get; } = [];
    public Task<ProcessResult> RunAsync(string exe, IEnumerable<string> args, string home, TimeSpan timeout, CancellationToken token = default, Func<string, StreamWriter, Task>? consume = null, bool capture = true)
    {
        var a = args.ToArray();
        Calls.Add(a);
        return Task.FromResult(run(a));
    }
}
