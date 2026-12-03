// herdr-toast: the URL protocol handler. Windows starts it when a Herdr notification is clicked. It runs without a window.
//  herdr-toast:focus/<terminal>   go to that agent's tab, then bring the Herdr window forward
//  herdr-toast:show               only bring the window forward
// Any link can open these addresses, so it does nothing but these two.
// The WinRT path a notification opens an address through refuses a script host (wscript and the like) as the handler, hence a program.
//  Build: csc.exe /nologo /target:winexe /out:herdr-toast.exe herdr-toast.cs
using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;

static class HerdrToast
{
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr hWnd);
    [DllImport("user32.dll")] static extern bool BringWindowToTop(IntPtr hWnd);
    [DllImport("user32.dll")] static extern void SwitchToThisWindow(IntPtr hWnd, bool fAltTab);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hWnd, IntPtr pid);
    [DllImport("user32.dll")] static extern bool AttachThreadInput(uint idAttach, uint idAttachTo, bool fAttach);
    [DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();
    [DllImport("user32.dll")] static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);

    // Windows stops another program from pulling a window forward (the foreground lock). When blocked, inject one Alt press and
    // release: whoever got the last input may bring a window forward. Try the other ways in turn too, and return which one worked.
    static string Raise(IntPtr h)
    {
        if (IsIconic(h)) ShowWindow(h, 9 /* SW_RESTORE */);
        if (SetForegroundWindow(h) && GetForegroundWindow() == h) return "set";
        keybd_event(0x12 /* VK_MENU */, 0, 0, UIntPtr.Zero);
        SetForegroundWindow(h);
        keybd_event(0x12, 0, 2 /* KEYEVENTF_KEYUP */, UIntPtr.Zero);
        if (GetForegroundWindow() == h) return "alt";
        SwitchToThisWindow(h, true);
        if (GetForegroundWindow() == h) return "switch";
        uint fg = GetWindowThreadProcessId(GetForegroundWindow(), IntPtr.Zero), me = GetCurrentThreadId();
        bool attached = fg != 0 && fg != me && AttachThreadInput(me, fg, true);
        try { BringWindowToTop(h); SetForegroundWindow(h); }
        finally { if (attached) AttachThreadInput(me, fg, false); }
        return GetForegroundWindow() == h ? "attach" : "no";
    }

    static int Main(string[] args)
    {
        string uri = args.Length > 0 ? args[0] : "";
        string rest = uri.Substring(uri.IndexOf(':') + 1).TrimEnd('/');
        string app = Environment.ExpandEnvironmentVariables(@"%LOCALAPPDATA%\Programs\herdr-app\herdr-app.exe");
        Match m = Regex.Match(rest, "^focus/([A-Za-z0-9_-]{1,64})$");
        string focus = "";
        if (m.Success)
        {
            var psi = new ProcessStartInfo(app, "do agent.focus --terminal " + m.Groups[1].Value) { UseShellExecute = false, CreateNoWindow = true };
            using (Process p = Process.Start(psi)) { p.WaitForExit(10000); focus = p.HasExited ? p.ExitCode.ToString() : "timeout"; }
        }
        else if (rest != "show")
        {
            Log("rejected " + uri);
            return 1;
        }
        // This process, started by the notification click, may bring a window forward; Herdr cannot do it by itself.
        // Clicked inside the notification center, that center is in front at that moment and blocks even injected input. Retry while it closes.
        string raised = "no-window";
        IntPtr win = IntPtr.Zero;
        foreach (Process p in Process.GetProcessesByName("herdr-app")) { if (p.MainWindowHandle != IntPtr.Zero) { win = p.MainWindowHandle; break; } }
        bool closedCenter = false;
        for (int i = 0; win != IntPtr.Zero && i < 12; i++)
        {
            string front = FrontName();
            // Clicked inside the notification center, it stays in front and nothing rises above it. Close it once with Esc.
            if (front == "ShellExperienceHost" && i >= 1 && !closedCenter)
            {
                keybd_event(0x1B /* VK_ESCAPE */, 0, 0, UIntPtr.Zero);
                keybd_event(0x1B, 0, 2 /* KEYEVENTF_KEYUP */, UIntPtr.Zero);
                closedCenter = true;
                System.Threading.Thread.Sleep(250);
                continue;
            }
            raised = Raise(win);
            if (raised != "no") { raised += "@" + i + (closedCenter ? "+esc" : ""); break; }
            raised = "no(front=" + front + (closedCenter ? ",esc" : "") + ")";
            System.Threading.Thread.Sleep(250);
        }
        Log(uri + " focus=" + focus + " raised=" + raised);
        return 0;
    }

    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);

    static string FrontName()
    {
        uint pid;
        GetWindowThreadProcessId(GetForegroundWindow(), out pid);
        try { return Process.GetProcessById((int)pid).ProcessName; } catch { return pid.ToString(); }
    }

    static void Log(string s)
    {
        // Log what came in and how it went. Empty the file once it grows large.
        try
        {
            string f = Path.Combine(Path.GetDirectoryName(typeof(HerdrToast).Assembly.Location), "click.log");
            if (File.Exists(f) && new FileInfo(f).Length > 65536) File.Delete(f);
            File.AppendAllText(f, DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + " " + s + "\r\n");
        }
        catch { }
    }
}
