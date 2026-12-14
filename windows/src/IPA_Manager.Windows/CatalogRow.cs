using System.Windows.Input;
using IPA_Manager.Domain;
namespace IPA_Manager.Windows;

internal sealed class AsyncCommand(Func<Task> action) : ICommand
{
    public event EventHandler? CanExecuteChanged { add { } remove { } }
    public bool CanExecute(object? parameter) => true;
    public async void Execute(object? parameter) => await action();
}
internal sealed class CatalogRow(StoreApp app, Func<Task> download, Func<Task> versions, bool enabled)
{
    public StoreApp App => app; public string Name => app.Name; public string Id => app.Id; public string Date => app.PurchaseDate; public string Kind => app.Kind; public bool Enabled => enabled;
    public ICommand Download { get; } = new AsyncCommand(download); public ICommand Versions { get; } = new AsyncCommand(versions);
}
