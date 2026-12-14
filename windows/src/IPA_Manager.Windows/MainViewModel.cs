using System.ComponentModel;
using System.Runtime.CompilerServices;
using IPA_Manager.Infrastructure;
namespace IPA_Manager.Windows;

public sealed class MainViewModel : INotifyPropertyChanged
{
    public Storage Storage { get; } = new(); public ProcessRunner Runner { get; } = new(); public Backend Backend
    {
        get;
    }
    public Authentication Auth
    {
        get;
    }
    public Library Library
    {
        get;
    }
    public Devices Devices
    {
        get;
    }
    public MainViewModel()
    {
        Backend = new(Storage, Runner);
        Auth = new(Storage, Backend);
        Library = new(Storage, new());
        Devices = new(Backend);
    }
    private bool busy; public bool Busy
    {
        get => busy; set
        {
            busy = value;
            Changed();
        }
    }
    private string status = ""; public string Status
    {
        get => status; set
        {
            status = value;
            Changed();
        }
    }
    public event PropertyChangedEventHandler? PropertyChanged; private void Changed([CallerMemberName] string? name = null) => PropertyChanged?.Invoke(this, new(name));
}
