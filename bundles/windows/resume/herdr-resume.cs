// herdr-resume.exe: the agents' side of the Windows auto-resume, so that a Claude Code session start or an opencode TUI does not
// start PowerShell. The shell side (start, prompt, command, backfill) stays in herdr-resume.ps1, which the shell already runs.
//
//  mark claude                             SessionStart hook. Reads the hook JSON from stdin
//  mark opencode <session> <dir> <pid>     opencode TUI plugin (opencode\herdr-resume\tui.js); <pid> is the TUI's process
//  mark agy                                agy's PreInvocation hook, before every model call. Reads the hook JSON from stdin, and
//                                          leaves at once when "<marker>.agy" already names this agy and its conversation
//  later <terminal> <at> <shell>           started by herdr-resume.ps1 when agy exits with 0: clears the record with those
//                                          resume.at and resume.shell 10 s on
//
// Every rule matches herdr-resume.ps1: the labels (resume.*), the marker file in data\ beside this program, the log, and a process
// identified as "pid@start time (FILETIME, UTC)", the value Claude's session file holds as procStart.
// Source is ASCII only: csc reads a file without a BOM in the system code page. Korean text is written as \u escapes.
//  Build: & "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /optimize /out:herdr-resume.exe herdr-resume.cs
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

static class HerdrResume
{
    const string Prefix = "resume.";
    static readonly string[] Keys = { "agent", "session", "cwd", "pid", "shell", "at" };
    static readonly UTF8Encoding Utf8 = new UTF8Encoding(false);
    static string DataDir;
    static string Sessions;

    class Fail : Exception { public Fail(string m) : base(m) { } }

    static int Main(string[] args)
    {
        try
        {
            DataDir = Path.Combine(Path.GetDirectoryName(typeof(HerdrResume).Assembly.Location), "data");
            string cfg = Environment.GetEnvironmentVariable("CLAUDE_CONFIG_DIR");
            if (string.IsNullOrEmpty(cfg)) cfg = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".claude");
            Sessions = Path.Combine(cfg, "sessions");
            if (args.Length == 2 && args[0] == "mark" && args[1] == "claude") MarkClaude();
            else if (args.Length == 5 && args[0] == "mark" && args[1] == "opencode") MarkOpencode(args[2], args[3], args[4]);
            else if (args.Length == 2 && args[0] == "mark" && args[1] == "agy") MarkAgy();
            else if (args.Length == 4 && args[0] == "later") Later(args[1], args[2], args[3]);
            else throw new Fail("\uc54c \uc218 \uc5c6\ub294 \uc0ac\uc6a9\ubc95\uc785\ub2c8\ub2e4: " + string.Join(" ", args));
            return 0;
        }
        catch (Exception e)
        {
            string msg = e is Fail ? e.Message : e.GetType().Name + ": " + e.Message;
            Console.Error.WriteLine("herdr-resume: " + msg);
            // Nobody reads a hook's or a detached job's stderr: agy keeps it in its own log only.
            if (args.Length > 0 && (args[0] == "later" || (args.Length > 1 && args[1] == "agy")))
                Log(Environment.GetEnvironmentVariable("HC_TERMINAL_ID") ?? "", "error: " + string.Join(" ", args) + ": " + msg);
            return 1;
        }
    }

    // ---- processes ----

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct PROCESSENTRY32
    {
        public uint dwSize, cntUsage, th32ProcessID;
        public IntPtr th32DefaultHeapID;
        public uint th32ModuleID, cntThreads, th32ParentProcessID;
        public int pcPriClassBase;
        public uint dwFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string szExeFile;
    }
    [DllImport("kernel32.dll", SetLastError = true)] static extern IntPtr CreateToolhelp32Snapshot(uint flags, uint pid);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool Process32FirstW(IntPtr snap, ref PROCESSENTRY32 e);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool Process32NextW(IntPtr snap, ref PROCESSENTRY32 e);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint access, bool inherit, uint pid);
    [DllImport("kernel32.dll")] static extern bool GetProcessTimes(IntPtr h, out long creation, out long exit, out long kernel, out long user);
    [DllImport("kernel32.dll")] static extern bool GetExitCodeProcess(IntPtr h, out uint code);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool WaitNamedPipeW(string name, uint timeout);

    static Dictionary<int, string> ExeNames = new Dictionary<int, string>();

    // pid -> parent pid, for every process, and each one's file name into ExeNames. A snapshot is what Win32_Process reads,
    // without starting WMI.
    static Dictionary<int, int> Parents()
    {
        var map = new Dictionary<int, int>();
        ExeNames.Clear();
        IntPtr snap = CreateToolhelp32Snapshot(2 /* TH32CS_SNAPPROCESS */, 0);
        if (snap == new IntPtr(-1)) throw new Win32Exception();
        try
        {
            var e = new PROCESSENTRY32();
            e.dwSize = (uint)Marshal.SizeOf(typeof(PROCESSENTRY32));
            for (bool ok = Process32FirstW(snap, ref e); ok; ok = Process32NextW(snap, ref e))
            {
                map[(int)e.th32ProcessID] = (int)e.th32ParentProcessID;
                ExeNames[(int)e.th32ProcessID] = e.szExeFile;
            }
        }
        finally { CloseHandle(snap); }
        return map;
    }

    // Creation time as FILETIME (UTC), or -1 when the process is gone or ended. Get-Process in the .ps1 sees no ended process either.
    static long Created(int pid)
    {
        if (pid <= 0) return -1;
        IntPtr h = OpenProcess(0x1000 /* PROCESS_QUERY_LIMITED_INFORMATION */, false, (uint)pid);
        if (h == IntPtr.Zero) return -1;
        try
        {
            long c, x, k, u;
            uint code;
            if (!GetProcessTimes(h, out c, out x, out k, out u)) return -1;
            if (GetExitCodeProcess(h, out code) && code != 259 /* STILL_ACTIVE */) return -1;
            return c;
        }
        finally { CloseHandle(h); }
    }

    static string Ident(int pid)
    {
        long c = Created(pid);
        return c < 0 ? null : pid + "@" + c;
    }

    static bool Alive(string ident)
    {
        if (string.IsNullOrEmpty(ident) || ident == "0") return false;
        int at = ident.IndexOf('@');
        int pid;
        if (at <= 0 || !int.TryParse(ident.Substring(0, at), out pid)) return false;
        return Ident(pid) == ident;
    }

    // From a process up to its oldest live ancestor. When a parent ends first, Windows can hand its pid to another process:
    // stop at a "parent" created after its child.
    static List<int> Chain(int start, Dictionary<int, int> parents)
    {
        var seen = new List<int>();
        int id = start;
        while (id > 4 && parents.ContainsKey(id) && !seen.Contains(id))
        {
            seen.Add(id);
            int parent = parents[id];
            long pc = Created(parent), ic = Created(id);
            if (!parents.ContainsKey(parent) || pc < 0 || ic < 0 || pc > ic) break;
            id = parent;
        }
        return seen;
    }

    // This process's session file if it is a running Claude Code. A leftover file pointing at a reused pid has a different procStart.
    static Dictionary<string, object> ClaudeSession(int pid)
    {
        string f = Path.Combine(Sessions, pid + ".json");
        if (!File.Exists(f)) return null;
        Dictionary<string, object> s;
        try { s = Json.Parse(File.ReadAllText(f, Utf8)) as Dictionary<string, object>; }
        catch (FormatException) { return null; }
        catch (IOException) { return null; }
        if (s == null) return null;
        object ps;
        if (s.TryGetValue("procStart", out ps) && ps != null && pid + "@" + Json.Text(ps) != Ident(pid)) return null;
        return s;
    }

    static bool IsAgy(int pid) { string n; return ExeNames.TryGetValue(pid, out n) && string.Equals(n, "agy.exe", StringComparison.OrdinalIgnoreCase); }

    // Whether the agent was started by the terminal's top program. Not when another agent sits in between (a claude -p or an
    // agy -p that session started). Nested shells in between are fine. Windows has no foreground process group; this stands in
    // for it.
    static bool DirectUnder(int owner, int top, List<int> chain)
    {
        if (owner == top) return true;
        for (int j = chain.IndexOf(owner) + 1; j > 0 && j < chain.Count; j++)
        {
            if (chain[j] == top) return true;
            if (ClaudeSession(chain[j]) != null || IsAgy(chain[j])) return false;
        }
        return false;
    }

    // ---- hc ----

    static string HcExe;

    static string Hc(params string[] args)
    {
        if (HcExe == null)
        {
            foreach (string dir in (Environment.GetEnvironmentVariable("PATH") ?? "").Split(';'))
            {
                if (dir.Length == 0) continue;
                string c;
                try { c = Path.Combine(dir.Trim('"'), "hc.exe"); } catch (ArgumentException) { continue; }
                if (File.Exists(c)) { HcExe = c; break; }
            }
            if (HcExe == null) HcExe = Path.Combine(Environment.GetEnvironmentVariable("LOCALAPPDATA") ?? "", @"Programs\herdr-core\hc.exe");
        }
        var psi = new ProcessStartInfo(HcExe, Quote(args))
        {
            UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true,
            StandardOutputEncoding = Utf8, StandardErrorEncoding = Utf8,
        };
        using (Process p = Process.Start(psi))
        {
            var err = p.StandardError.ReadToEndAsync();
            string outp = p.StandardOutput.ReadToEnd();
            p.WaitForExit();
            if (p.ExitCode != 0)
                throw new Fail("hc " + string.Join(" ", args) + " \uac00 \uc2e4\ud328\ud588\uc2b5\ub2c8\ub2e4: " + (err.Result + outp).Trim());
            return outp;
        }
    }

    // The CommandLineToArgvW rules hc.exe parses its command line with.
    static string Quote(string[] args)
    {
        var sb = new StringBuilder();
        foreach (string a in args)
        {
            if (sb.Length > 0) sb.Append(' ');
            if (a.Length > 0 && a.IndexOfAny(new[] { ' ', '\t', '"' }) < 0) { sb.Append(a); continue; }
            sb.Append('"');
            int bs = 0;
            foreach (char ch in a)
            {
                if (ch == '\\') { bs++; continue; }
                if (ch == '"') { sb.Append('\\', bs * 2 + 1); sb.Append('"'); bs = 0; continue; }
                sb.Append('\\', bs); bs = 0; sb.Append(ch);
            }
            sb.Append('\\', bs * 2);
            sb.Append('"');
        }
        return sb.ToString();
    }

    static Dictionary<string, object> Term(string t) { return (Dictionary<string, object>)Json.Parse(Hc("get", t, "--json")); }

    static Dictionary<string, string> Rec(Dictionary<string, object> info)
    {
        var r = new Dictionary<string, string>();
        object l;
        if (info.TryGetValue("labels", out l) && l is Dictionary<string, object>)
            foreach (var kv in (Dictionary<string, object>)l)
                if (kv.Key.StartsWith(Prefix, StringComparison.Ordinal)) r[kv.Key.Substring(Prefix.Length)] = Json.Text(kv.Value);
        return r;
    }

    static string Get(Dictionary<string, string> r, string k) { string v; return r.TryGetValue(k, out v) ? v : ""; }

    // ---- record ----

    static string Need(string name)
    {
        string v = Environment.GetEnvironmentVariable(name);
        if (string.IsNullOrEmpty(v)) throw new Fail(name + " \uac00 \uc5c6\uc2b5\ub2c8\ub2e4");
        return v;
    }

    // One socket per core, and the same address can exist in another core. The rule must match profile.ps1.
    static string FlagPath(string t)
    {
        var sb = new StringBuilder();
        foreach (char ch in Need("HC_TERMINAL_SOCKET")) sb.Append("\\/:*?\"<>|".IndexOf(ch) >= 0 ? '%' : ch);
        return Path.Combine(DataDir, sb + "-" + t);
    }

    static void Log(string t, string msg)
    {
        string f = Path.Combine(DataDir, "log.txt");
        string sock = Environment.GetEnvironmentVariable("HC_TERMINAL_SOCKET") ?? "";
        string core = sock.Substring(Math.Max(sock.LastIndexOf('\\'), sock.LastIndexOf('/')) + 1);
        if (core.StartsWith("herdr-core-", StringComparison.Ordinal)) core = core.Substring(11);
        if (core.EndsWith(".sock", StringComparison.Ordinal)) core = core.Substring(0, core.Length - 5);
        string line = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss.fff") + " " + core + "/" + t + " " + msg + "\r\n";
        // Shells brought back together after a reboot write at once, and Windows refuses a second writer: retry for up to half a second.
        for (int attempt = 1; ; attempt++)
        {
            try
            {
                Directory.CreateDirectory(DataDir);
                if (File.Exists(f) && new FileInfo(f).Length > 1024 * 1024)
                {
                    File.Delete(f + ".old");
                    File.Move(f, f + ".old");
                }
                File.AppendAllText(f, line, Utf8);
                return;
            }
            catch (IOException e)
            {
                if (attempt < 50) { System.Threading.Thread.Sleep(10); continue; }
                Console.Error.WriteLine("herdr-resume: " + f + " \uc5d0 \uae30\ub85d\uc744 \ub0a8\uae30\uc9c0 \ubabb\ud588\uc2b5\ub2c8\ub2e4: " + e.Message);
                return;
            }
            catch (UnauthorizedAccessException e)
            {
                Console.Error.WriteLine("herdr-resume: " + f + " \uc5d0 \uae30\ub85d\uc744 \ub0a8\uae30\uc9c0 \ubabb\ud588\uc2b5\ub2c8\ub2e4: " + e.Message);
                return;
            }
        }
    }

    static void Record(string t, string agent, string session, string cwd, string agentId, string topId)
    {
        long at = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
        Hc("label", t, Prefix + "agent=" + agent, Prefix + "session=" + session, Prefix + "cwd=" + cwd, Prefix + "pid=" + agentId,
           Prefix + "shell=" + topId, Prefix + "at=" + at);
        string f = FlagPath(t);
        Directory.CreateDirectory(Path.GetDirectoryName(f));
        File.WriteAllText(f, agentId, Utf8);
        Log(t, "mark " + agent + " " + session + " agent=" + agentId + " shell=" + topId);
    }

    // Deletes the markers of terminals this core no longer has: a tab closed while its agent runs leaves one, with no shell left
    // to delete it. Markers of other cores are left, since only this core can be asked.
    static void Prune(string t)
    {
        string prefix = Path.GetFileName(FlagPath(""));
        // The folder is read first: a terminal recorded after the list was taken would lose its marker.
        string[] files = Directory.GetFiles(DataDir);
        var there = new HashSet<string>();
        var all = (Dictionary<string, object>)Json.Parse(Hc("ls", "--all", "--json"));
        foreach (object o in (List<object>)all["terminals"]) there.Add(Json.Text(((Dictionary<string, object>)o)["address"]));
        var failed = new List<string>();
        foreach (string f in files)
        {
            string name = Path.GetFileName(f);
            if (!name.StartsWith(prefix, StringComparison.Ordinal)) continue;
            string addr = name.Substring(prefix.Length);
            int dot = addr.IndexOf('.');  // "<t>", "<t>.agy" or "<t>.ending"
            if (dot >= 0) addr = addr.Substring(0, dot);
            // A longer pipe name can start with this one; its markers carry a "-" after it.
            if (!Alnum(addr) || there.Contains(addr)) continue;
            try { File.Delete(f); }
            catch (IOException e) { failed.Add(name + " (" + e.Message + ")"); }
            catch (UnauthorizedAccessException e) { failed.Add(name + " (" + e.Message + ")"); }
        }
        if (failed.Count > 0)
        {
            string msg = "\ub0a8\uc740 \ub9c8\ucee4\ub97c \uc9c0\uc6b0\uc9c0 \ubabb\ud588\uc2b5\ub2c8\ub2e4: " + string.Join(", ", failed.ToArray());
            Log(t, "prune: " + msg);
            throw new Fail(msg);
        }
    }

    static bool Alnum(string s)
    {
        if (s.Length == 0) return false;
        foreach (char ch in s) if (!char.IsLetterOrDigit(ch)) return false;
        return true;
    }

    static void Clear(string t, string why)
    {
        var a = new List<string> { "label", t };
        foreach (string k in Keys) a.Add(Prefix + k + "=");
        Hc(a.ToArray());
        foreach (string f in new[] { FlagPath(t), FlagPath(t) + ".agy", FlagPath(t) + ".ending" })
            try { File.Delete(f); } catch (IOException) { }
        Log(t, "clear: " + why);
    }

    // Clear the record of the same conversation left in another terminal once its agent has ended; kept, a conversation ended
    // here would reopen there after a reboot. The record of a lost terminal (its shell is gone) is left to start.
    static void ClearElsewhere(string t, string session)
    {
        var found = (Dictionary<string, object>)Json.Parse(Hc("ls", "--json", "--label", Prefix + "session=" + session));
        foreach (object o in (List<object>)found["terminals"])
        {
            string addr = Json.Text(((Dictionary<string, object>)o)["address"]);
            if (addr == t) continue;
            var r = Rec(Term(addr));
            if (Get(r, "session") == session && Alive(Get(r, "shell")) && Get(r, "pid") != "0" && !Alive(Get(r, "pid")))
                Clear(addr, "\uac19\uc740 \ub300\ud654\ub97c " + t + " \uc5d0\uc11c \ub2e4\uc2dc \uae30\ub85d\ud568");
        }
    }

    static void MarkClaude()
    {
        var hook = (Dictionary<string, object>)Json.Parse(new StreamReader(Console.OpenStandardInput(), Utf8).ReadToEnd());
        string t = Environment.GetEnvironmentVariable("HC_TERMINAL_ID");
        if (string.IsNullOrEmpty(t)) return;  // outside a Herdr terminal
        var parents = Parents();
        int me = Process.GetCurrentProcess().Id;
        if (!parents.ContainsKey(me)) throw new Fail("\uc790\uae30 \ud504\ub85c\uc138\uc2a4\ub97c \ubaa9\ub85d\uc5d0\uc11c \ucc3e\uc9c0 \ubabb\ud588\uc2b5\ub2c8\ub2e4");
        var chain = Chain(parents[me], parents);
        int owner = -1;
        foreach (int id in chain) if (ClaudeSession(id) != null) { owner = id; break; }
        if (owner < 0)
            throw new Fail("\uc774 \ud6c5\uc744 \ub744\uc6b4 Claude Code \ud504\ub85c\uc138\uc2a4\ub97c \ucc3e\uc9c0 \ubabb\ud588\uc2b5\ub2c8\ub2e4(" + Sessions +
                           "\\<pid>.json \uc774 \uc5c6\uc2b5\ub2c8\ub2e4)");
        int top = Convert.ToInt32(Term(t)["pid"]);
        if (!DirectUnder(owner, top, chain)) return;
        string session = Json.Text(hook["session_id"]);
        Record(t, "claude", session, Json.Text(hook["cwd"]), Ident(owner), Ident(top));
        ClearElsewhere(t, session);
        Prune(t);
    }

    static void MarkAgy()
    {
        string input = new StreamReader(Console.OpenStandardInput(), Utf8).ReadToEnd();
        string t = Environment.GetEnvironmentVariable("HC_TERMINAL_ID");
        if (string.IsNullOrEmpty(t) || string.IsNullOrEmpty(Environment.GetEnvironmentVariable("HC_TERMINAL_SOCKET"))) return;
        var parents = Parents();
        int me = Process.GetCurrentProcess().Id;
        if (!parents.ContainsKey(me)) throw new Fail("\uc790\uae30 \ud504\ub85c\uc138\uc2a4\ub97c \ubaa9\ub85d\uc5d0\uc11c \ucc3e\uc9c0 \ubabb\ud588\uc2b5\ub2c8\ub2e4");
        var chain = Chain(parents[me], parents);
        int agy = -1;
        foreach (int id in chain) if (IsAgy(id)) { agy = id; break; }
        if (agy < 0) throw new Fail("\uc774 \ud6c5\uc744 \ub744\uc6b4 agy \ud504\ub85c\uc138\uc2a4\ub97c \ucc3e\uc9c0 \ubabb\ud588\uc2b5\ub2c8\ub2e4");
        var hook = (Dictionary<string, object>)Json.Parse(input);
        object rootObj;
        // A sub-agent's calls carry its own conversationId; the root is the conversation to reopen.
        if (!hook.TryGetValue("rootConversationId", out rootObj) || string.IsNullOrEmpty(Json.Text(rootObj)))
            throw new Fail("\ud6c5 \uc785\ub825\uc5d0 rootConversationId \uac00 \uc5c6\uc2b5\ub2c8\ub2e4");
        string root = Json.Text(rootObj);
        string ident = Ident(agy);
        string last = FlagPath(t) + ".agy";
        if (File.Exists(last) && File.ReadAllText(last, Utf8) == ident + " " + root) return;
        int top = Convert.ToInt32(Term(t)["pid"]);
        if (!DirectUnder(agy, top, Chain(agy, parents))) return;
        Record(t, "agy", root, Json.Text(hook["cwd"]), ident, Ident(top));
        File.WriteAllText(last, ident + " " + root, Utf8);
        ClearElsewhere(t, root);
        Prune(t);
    }

    // Whether the core answers: its pipe exists. Never asks hc, since any hc command starts a stopped core, which brings its kept
    // terminals back and reopens them.
    static bool CoreUp()
    {
        string pipe = Need("HC_TERMINAL_SOCKET");
        if (!pipe.StartsWith(@"\\.\pipe\", StringComparison.OrdinalIgnoreCase)) throw new Fail("HC_TERMINAL_SOCKET \uac00 \ud30c\uc774\ud504\uac00 \uc544\ub2d9\ub2c8\ub2e4: " + pipe);
        if (WaitNamedPipeW(pipe, 1000)) return true;
        int e = Marshal.GetLastWin32Error();
        if (e == 2) return false;    // ERROR_FILE_NOT_FOUND: no such pipe
        if (e == 121) return true;   // ERROR_SEM_TIMEOUT: there, every instance busy
        throw new Win32Exception(e);
    }

    // Clears an agy record that ended with 0, some seconds after herdr-resume.ps1 started this, if it is still that record. A
    // shutdown ends this process first; a stopped core does not, so it looks at the core's pipe before any hc call.
    static void Later(string t, string at, string shell)
    {
        string s = Environment.GetEnvironmentVariable("HERDR_RESUME_LATER_S");
        double wait = string.IsNullOrEmpty(s) ? 10 : double.Parse(s, System.Globalization.CultureInfo.InvariantCulture);
        System.Threading.Thread.Sleep(TimeSpan.FromSeconds(wait));
        if (!CoreUp()) return;  // the core stopped: the record stays for the next start
        var all = (Dictionary<string, object>)Json.Parse(Hc("ls", "--all", "--json"));
        bool there = false;
        foreach (object o in (List<object>)all["terminals"]) if (Json.Text(((Dictionary<string, object>)o)["address"]) == t) there = true;
        if (!there) return;  // the tab was closed
        var rec = Rec(Term(t));
        // Recorded again or cleared since; or Invoke-Start took it over after a core crash to reopen it, which keeps resume.at.
        if (Get(rec, "at") == at && Get(rec, "shell") == shell) Clear(t, "agy exited 0, " + wait + " s ago");
    }

    static void MarkOpencode(string session, string cwd, string pidText)
    {
        string t = Environment.GetEnvironmentVariable("HC_TERMINAL_ID");
        if (string.IsNullOrEmpty(t)) return;
        int pid;
        if (!int.TryParse(pidText, out pid) || pid <= 0) throw new Fail("pid \uac00 \uc22b\uc790\uac00 \uc544\ub2d9\ub2c8\ub2e4: " + pidText);
        var parents = Parents();
        var chain = Chain(pid, parents);
        int top = Convert.ToInt32(Term(t)["pid"]);
        if (!DirectUnder(pid, top, chain)) return;
        Record(t, "opencode", session, cwd, Ident(pid), Ident(top));
        ClearElsewhere(t, session);
        Prune(t);
    }
}

// A JSON reader for hc's output, the hook input and Claude's session files: objects, arrays, strings, numbers, true, false, null.
static class Json
{
    public static object Parse(string s)
    {
        int i = 0;
        object v = Value(s, ref i);
        Ws(s, ref i);
        if (i != s.Length) throw new FormatException("JSON: trailing text at " + i);
        return v;
    }

    public static string Text(object v)
    {
        if (v == null) return "";
        if (v is long) return ((long)v).ToString(System.Globalization.CultureInfo.InvariantCulture);
        if (v is double) return ((double)v).ToString("R", System.Globalization.CultureInfo.InvariantCulture);
        if (v is bool) return (bool)v ? "true" : "false";
        return v.ToString();
    }

    static void Ws(string s, ref int i) { while (i < s.Length && char.IsWhiteSpace(s[i])) i++; }

    static object Value(string s, ref int i)
    {
        Ws(s, ref i);
        if (i >= s.Length) throw new FormatException("JSON: unexpected end");
        char c = s[i];
        if (c == '{')
        {
            var o = new Dictionary<string, object>();
            i++; Ws(s, ref i);
            if (i < s.Length && s[i] == '}') { i++; return o; }
            while (true)
            {
                Ws(s, ref i);
                string k = Str(s, ref i);
                Ws(s, ref i);
                if (i >= s.Length || s[i] != ':') throw new FormatException("JSON: ':' expected at " + i);
                i++;
                o[k] = Value(s, ref i);
                Ws(s, ref i);
                if (i < s.Length && s[i] == ',') { i++; continue; }
                if (i < s.Length && s[i] == '}') { i++; return o; }
                throw new FormatException("JSON: ',' or '}' expected at " + i);
            }
        }
        if (c == '[')
        {
            var a = new List<object>();
            i++; Ws(s, ref i);
            if (i < s.Length && s[i] == ']') { i++; return a; }
            while (true)
            {
                a.Add(Value(s, ref i));
                Ws(s, ref i);
                if (i < s.Length && s[i] == ',') { i++; continue; }
                if (i < s.Length && s[i] == ']') { i++; return a; }
                throw new FormatException("JSON: ',' or ']' expected at " + i);
            }
        }
        if (c == '"') return Str(s, ref i);
        if (string.CompareOrdinal(s, i, "true", 0, 4) == 0) { i += 4; return true; }
        if (string.CompareOrdinal(s, i, "false", 0, 5) == 0) { i += 5; return false; }
        if (string.CompareOrdinal(s, i, "null", 0, 4) == 0) { i += 4; return null; }
        int st = i;
        while (i < s.Length && "+-0123456789.eE".IndexOf(s[i]) >= 0) i++;
        // An integer stays a long: procStart is a FILETIME, past the 53 bits a double holds exactly.
        long n;
        if (i > st && long.TryParse(s.Substring(st, i - st), System.Globalization.NumberStyles.AllowLeadingSign,
                                    System.Globalization.CultureInfo.InvariantCulture, out n))
            return n;
        double d;
        if (i == st || !double.TryParse(s.Substring(st, i - st), System.Globalization.NumberStyles.Float,
                                        System.Globalization.CultureInfo.InvariantCulture, out d))
            throw new FormatException("JSON: bad value at " + st);
        return d;
    }

    static string Str(string s, ref int i)
    {
        if (i >= s.Length || s[i] != '"') throw new FormatException("JSON: string expected at " + i);
        var sb = new StringBuilder();
        i++;
        while (i < s.Length)
        {
            char c = s[i++];
            if (c == '"') return sb.ToString();
            if (c != '\\') { sb.Append(c); continue; }
            if (i >= s.Length) break;
            char e = s[i++];
            switch (e)
            {
                case 'n': sb.Append('\n'); break;
                case 't': sb.Append('\t'); break;
                case 'r': sb.Append('\r'); break;
                case 'b': sb.Append('\b'); break;
                case 'f': sb.Append('\f'); break;
                case 'u':
                    if (i + 4 > s.Length) throw new FormatException("JSON: bad \\u escape");
                    sb.Append((char)Convert.ToInt32(s.Substring(i, 4), 16));
                    i += 4;
                    break;
                default: sb.Append(e); break;
            }
        }
        throw new FormatException("JSON: unterminated string");
    }
}
