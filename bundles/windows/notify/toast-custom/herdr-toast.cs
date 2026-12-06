// herdr-toast: posts and removes Herdr's Windows notifications, and handles their clicks. It runs without a window.
//  herdr-toast post <tag> <title> <body> [<click uri>]   posts silently; the same tag replaces the earlier notification
//  herdr-toast remove <tag>...                          removes those notifications from the notification center
//  herdr-toast herdr-toast:focus/<terminal>             (a click) go to that agent's tab, then bring the Herdr window forward
//  herdr-toast herdr-toast:show                         (a click) only bring the window forward
// Notifications show under the name (Herdr) registered at HKCU\Software\Classes\AppUserModelId\Herdr.Notify.
// Any link can open the herdr-toast: addresses, so a click does nothing but those two.
// The WinRT path a notification opens an address through refuses a script host (wscript and the like) as the handler, hence a program.
// Source is ASCII only: csc reads a file without a BOM in the system code page. Korean text is written as \u escapes.
//  Build (the WinRT types come from Windows' own metadata; nothing is installed):
//   $fw = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319"; $md = "$env:WINDIR\System32\WinMetadata"
//   & "$fw\csc.exe" /nologo /target:winexe /out:herdr-toast.exe "/r:$md\Windows.Data.winmd" "/r:$md\Windows.UI.winmd" `
//     "/r:$md\Windows.Foundation.winmd" "/r:$fw\System.Runtime.WindowsRuntime.dll" "/r:$fw\System.Runtime.dll" herdr-toast.cs
using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using Microsoft.Win32;
using Windows.Data.Xml.Dom;
using Windows.UI.Notifications;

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

    const string AppId = "Herdr.Notify";
    const string Group = "herdr";

    // Exit code 1 with the reason on stderr: the mod draws it in the window when a notification cannot be posted.
    static int Toast(string[] a)
    {
        try
        {
            using (RegistryKey k = Registry.CurrentUser.OpenSubKey(@"Software\Classes\AppUserModelId\" + AppId))
            {
                if (k == null) throw new Exception("\uc54c\ub9bc \uc571 \uc774\ub984(" + AppId + ")\uc774 \ub4f1\ub85d\ub3fc \uc788\uc9c0 \uc54a\uc2b5\ub2c8\ub2e4");
            }
            if (a[0] == "post")
            {
                if (a.Length < 4) throw new Exception("\uc0ac\uc6a9\ubc95: post <tag> <title> <body> [<click uri>]");
                string launch = a.Length > 4 && a[4].Length > 0 ? " activationType=\"protocol\" launch=\"" + Esc(a[4]) + "\"" : "";
                var xml = new XmlDocument();
                xml.LoadXml("<toast" + launch + "><visual><binding template=\"ToastGeneric\"><text>" + Esc(a[2]) + "</text><text>" +
                            Esc(a[3]) + "</text></binding></visual><audio silent=\"true\"/></toast>");
                var n = new ToastNotification(xml);
                n.Tag = a[1];
                n.Group = Group;
                ToastNotificationManager.CreateToastNotifier(AppId).Show(n);
            }
            else
            {
                for (int i = 1; i < a.Length; i++) ToastNotificationManager.History.Remove(a[i], Group, AppId);
            }
            return 0;
        }
        catch (Exception e)
        {
            Console.Error.WriteLine(e.Message);
            return 1;
        }
    }

    static string Esc(string s) { return System.Security.SecurityElement.Escape(s); }

    static int Main(string[] args)
    {
        if (args.Length > 0 && (args[0] == "post" || args[0] == "remove")) return Toast(args);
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
