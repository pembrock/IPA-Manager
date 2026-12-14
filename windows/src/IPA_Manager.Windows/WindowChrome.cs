using System.Runtime.InteropServices;
using Microsoft.UI.Xaml;
using WinRT.Interop;
namespace IPA_Manager.Windows;

internal sealed class WindowChrome
{
    private readonly IntPtr hwnd; private readonly Subclass callback;
    public WindowChrome(Window window, FrameworkElement root)
    {
        hwnd = WindowNative.GetWindowHandle(window);
        callback = Procedure;
        SetWindowSubclass(hwnd, callback, 1, IntPtr.Zero);
        root.ActualThemeChanged += (_, _) => Theme(root);
        Theme(root);
    }
    private void Theme(FrameworkElement root)
    {
        int dark = root.ActualTheme == ElementTheme.Dark ? 1 : 0;
        DwmSetWindowAttribute(hwnd, 20, ref dark, 4);
    }
    private IntPtr Procedure(IntPtr window, uint message, IntPtr w, IntPtr l, UIntPtr id, IntPtr data)
    {
        if (message == 0x24)
        {
            var m = Marshal.PtrToStructure<MinMax>(l);
            double scale = GetDpiForWindow(window) / 96d;
            m.Minimum = new()
            {
                X = (int)(1000 * scale),
                Y = (int)(640 * scale)
            };
            Marshal.StructureToPtr(m, l, false);
            return IntPtr.Zero;
        }
        return DefSubclassProc(window, message, w, l);
    }
    [StructLayout(LayoutKind.Sequential)]
    private struct Point
    {
        public int X, Y;
    }
    [StructLayout(LayoutKind.Sequential)]
    private struct MinMax
    {
        public Point Reserved, Maximum, Position, Minimum, MaximumTrack;
    }
    private delegate IntPtr Subclass(IntPtr hwnd, uint msg, IntPtr w, IntPtr l, UIntPtr id, IntPtr data);
    [DllImport("comctl32.dll")] private static extern bool SetWindowSubclass(IntPtr hwnd, Subclass callback, UIntPtr id, IntPtr data);
    [DllImport("comctl32.dll")] private static extern IntPtr DefSubclassProc(IntPtr hwnd, uint msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] private static extern uint GetDpiForWindow(IntPtr hwnd);
    [DllImport("dwmapi.dll")] private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attribute, ref int value, int size);
}
