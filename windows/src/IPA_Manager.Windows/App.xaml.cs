using Microsoft.UI.Xaml;
namespace IPA_Manager.Windows;

public partial class App : Microsoft.UI.Xaml.Application
{
    private Window? window; private Mutex? mutex;
    public App()
    {
        InitializeComponent();
        UnhandledException += (_, e) => { try { var folder = System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "IPA Manager", "Diagnostics"); System.IO.Directory.CreateDirectory(folder); Infrastructure.Storage.Restrict(folder); System.IO.File.WriteAllText(System.IO.Path.Combine(folder, "last-error.txt"), Infrastructure.ProcessRunner.Safe(e.Exception.ToString())); } catch { } };
    }
    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        mutex = new Mutex(true, "Local\\IPAManager.Native.Session", out var first);
        if (!first)
        {
            Exit();
            return;
        }
        window = new MainWindow();
        window.Activate();
    }
}

