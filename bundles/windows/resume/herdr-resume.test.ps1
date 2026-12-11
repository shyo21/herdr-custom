# Tests for herdr-resume.ps1, herdr-resume.exe and profile.ps1. Exits 0 when all pass, otherwise with the number of failures.
#
#  pwsh -NoProfile -File herdr-resume.test.ps1 [-Dir <folder holding the three files>] [-Session <core name>] [-Root <work folder>] [-Keep]
#
# Runs against its own herdr-core (HC_SESSION, a new name each run unless -Session gives one) and its own CLAUDE_CONFIG_DIR.
# Shells read the real $PROFILE, whose last lines pick the test profile.ps1 under CLAUDE_CONFIG_DIR. A reboot is simulated
# by ending that core's holder and core and starting it again.
# The agent is a stub that records how it was started. The person's core and terminals are never touched.
param(
    [string]$Dir = $PSScriptRoot,
    [string]$Session = '',
    [string]$Root = (Join-Path $env:LOCALAPPDATA 'Temp'),
    [switch]$Keep
)
$ErrorActionPreference = 'Stop'
$hcExe = (Get-Command hc -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
if (-not $hcExe) { $hcExe = Join-Path $env:LOCALAPPDATA 'Programs\herdr-core\hc.exe' }
$realProfile = $PROFILE.CurrentUserCurrentHost
if (-not (Select-String -LiteralPath $realProfile -SimpleMatch 'herdr-resume\profile.ps1' -Quiet -ErrorAction SilentlyContinue)) {
    Write-Host "FATAL: $realProfile 에 herdr-resume 줄이 없습니다"; exit 99
}

if (-not (Test-Path -LiteralPath (Join-Path $Dir 'herdr-resume.exe'))) {
    Write-Host "FATAL: $Dir 에 herdr-resume.exe 가 없습니다. herdr-resume.cs 를 먼저 컴파일하십시오"; exit 99
}
$id = [guid]::NewGuid().ToString('N').Substring(0, 6)
$since = Get-Date
# A core an earlier run left must never be the one this run talks to.
if (-not $Session) { $Session = "hrt-$id" }
$D = Join-Path $Root "hrt-$id"
$H = Join-Path $D 'claude'
$R = Join-Path $H 'herdr-resume'
$LOG = Join-Path $D 'log'
New-Item -ItemType Directory -Force $R, (Join-Path $H 'sessions'), (Join-Path $D 'w'), (Join-Path $D 'stubs') | Out-Null
New-Item -ItemType File $LOG | Out-Null
Copy-Item (Join-Path $Dir 'herdr-resume.ps1') $R
$SCRIPT = Join-Path $R 'herdr-resume.ps1'
Copy-Item (Join-Path $Dir 'herdr-resume.exe') $R
$MARK = Join-Path $R 'herdr-resume.exe'
$DATALOG = Join-Path $R 'data\log.txt'

# Several processes write the log. On a sharing violation, write again a moment later.
$logFn = 'function __L($s) { for ($i = 0; $i -lt 100; $i++) { try { [IO.File]::AppendAllText($env:HRT_LOG, "$s`r`n"); return } catch { Start-Sleep -Milliseconds 20 } } }'

# Test profile.ps1: the stub claude and logging lines around the real profile.ps1.
# claude is started as a script, shaped like npm's claude.ps1, as the real one is. A function receives arguments differently and hides the bug.
$stub = Join-Path $D 'stubs\claude.ps1'
$agyExe = Join-Path $D 'stubs\agy.exe'
$launcher = Join-Path $D 'stubs\claude-launcher.ps1'
$ostub = Join-Path $D 'stubs\opencode.ps1'
$olauncher = Join-Path $D 'stubs\opencode-launcher.ps1'
@"
& pwsh -NoProfile -NoLogo -File '$ostub' `$args
exit `$LASTEXITCODE
"@ | Set-Content -LiteralPath $olauncher -Encoding utf8
@"
& pwsh -NoProfile -NoLogo -File '$stub' `$args
exit `$LASTEXITCODE
"@ | Set-Content -LiteralPath $launcher -Encoding utf8
@"
$logFn
Set-Alias -Name claude -Value '$launcher' -Scope Global
Set-Alias -Name opencode -Value '$olauncher' -Scope Global
Set-Alias -Name agy -Value '$agyExe' -Scope Global
try { Set-PSReadLineOption -HistorySaveStyle SaveNothing } catch {}
"@ + "`r`n" + (Get-Content -LiteralPath (Join-Path $Dir 'profile.ps1') -Raw) + "`r`n" + @'
# A program running after this line in a profile (oh-my-posh init and the like) changes $LASTEXITCODE.
cmd /c exit 0
__L "rc-done $env:HC_TERMINAL_ID $PID $env:HC_TERMINAL_SOCKET"
'@ | Set-Content -LiteralPath (Join-Path $R 'profile.ps1') -Encoding utf8

# Stub claude: writes a session file, calls mark as the SessionStart hook would, waits for Ctrl+C/Ctrl+D and exits 0.
# --resume gone-* fails like a deleted conversation.
@"
param([Parameter(ValueFromRemainingArguments = `$true)][string[]]`$A = @())
$logFn
"@ + "`r`n" + @'
$sid = $env:STUB_SID
if ($A.Count -ge 2 -and $A[0] -eq '--resume') { $sid = $A[1] }
$here = (Get-Location).Path
# Arguments that arrive joined into one (the real claude fails with unknown option) are logged as such, and it exits.
if ($A | Where-Object { $_ -match '\s' }) { __L "bad-args [$($A -join '|')]"; exit 2 }
__L "claude $($A -join ' ') | $here"
if ($A.Count -ge 2 -and $A[0] -eq '--resume' -and $sid -like 'gone-*') {
    [Console]::Error.WriteLine("No conversation found with session ID: $sid"); exit 1
}
$start = (Get-Process -Id $PID).StartTime.ToFileTimeUtc()
[IO.File]::WriteAllText("$env:CLAUDE_CONFIG_DIR\sessions\$PID.json", (@{ pid = $PID; sessionId = $sid; cwd = $here; procStart = $start } | ConvertTo-Json -Compress))
# Before mark: the suite sends Ctrl+C as soon as the label shows, and one that arrives as a signal right before ReadKey
# is lost and leaves the stub waiting for good.
[Console]::TreatControlCAsInput = $true
if (-not $env:STUB_NOMARK) {
    @{ session_id = $sid; cwd = $here; source = 'startup' } | ConvertTo-Json -Compress | & $env:HRT_MARK mark claude
    if ($LASTEXITCODE -ne 0) { __L "mark-failed $sid" }
}
if ($env:STUB_INNER) { Start-Process pwsh -ArgumentList '-NoProfile', '-NoLogo', '-File', "$PSScriptRoot\inner.ps1" -NoNewWindow }
# An agy -p this session runs: not started by the terminal's top shell.
if ($env:STUB_INNER_AGY) { $env:STUB_SID = $env:STUB_INNER_AGY; $env:STUB_ONESHOT = '1'; & "$PSScriptRoot\agy.exe"; $env:STUB_SID = $sid; Remove-Item Env:STUB_ONESHOT }
__L "running $sid $PID"
while ($true) {
    $k = [Console]::ReadKey($true)
    if (($k.Modifiers -band [ConsoleModifiers]::Control) -and ($k.Key -eq 'C' -or $k.Key -eq 'D')) { exit 0 }
}
'@ | Set-Content -LiteralPath $stub -Encoding utf8

# Stub opencode: records itself the way the TUI plugin does (mark opencode <session> <folder> <its pid>), waits for Ctrl+C/Ctrl+D.
@"
param([Parameter(ValueFromRemainingArguments = `$true)][string[]]`$A = @())
$logFn
"@ + "`r`n" + @'
$sid = $env:STUB_SID
if ($A.Count -ge 2 -and $A[0] -eq '--session') { $sid = $A[1] }
$here = (Get-Location).Path
__L "opencode $($A -join ' ') | $here"
# Before mark, as in the claude stub.
[Console]::TreatControlCAsInput = $true
& $env:HRT_MARK mark opencode $sid $here $PID
if ($LASTEXITCODE -ne 0) { __L "mark-failed $sid" }
__L "running $sid $PID"
while ($true) {
    $k = [Console]::ReadKey($true)
    if (($k.Modifiers -band [ConsoleModifiers]::Control) -and ($k.Key -eq 'C' -or $k.Key -eq 'D')) { exit 0 }
}
'@ | Set-Content -LiteralPath $ostub -Encoding utf8

# Something like a claude -p an agent started with its Bash tool: not started directly by the terminal's top shell.
$logFn + "`r`n" + @'
$start = (Get-Process -Id $PID).StartTime.ToFileTimeUtc()
[IO.File]::WriteAllText("$env:CLAUDE_CONFIG_DIR\sessions\$PID.json", (@{ pid = $PID; sessionId = 'S-INNER'; cwd = 'C:\'; procStart = $start } | ConvertTo-Json -Compress))
'{"session_id":"S-INNER","cwd":"C:\\","source":"startup"}' | & $env:HRT_MARK mark claude
__L "inner-done $LASTEXITCODE"
'@ | Set-Content -LiteralPath (Join-Path $D 'stubs\inner.ps1') -Encoding utf8

# Stub agy: a compiled agy.exe, since herdr-resume.exe looks for a parent named agy.exe. Before each "model call" it runs the
# PreInvocation hook as agy does, through cmd.exe /c, with the hook JSON on stdin. Keys: Ctrl+C or Ctrl+D exit 0, n calls the model
# for the conversation in agy-next, i runs the stub as an agy -p (one call) for the conversation in agy-inner, x exits 3 (a crash).
# Reopened (-r) with a file agy-idle-<id>, it makes no call; STUB_ONESHOT makes one call and exits 0, like an agy -p another agent
# runs. agy-raw replaces the hook JSON.
$agySrc = Join-Path $D 'stubs\agy.cs'
@'
using System;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Threading;

static class AgyStub
{
    static readonly string LogPath = Environment.GetEnvironmentVariable("HRT_LOG");
    static readonly string Dir = Path.GetDirectoryName(LogPath);

    static void L(string s)
    {
        for (int i = 0; i < 100; i++)
        {
            try { File.AppendAllText(LogPath, s + "\r\n", new UTF8Encoding(false)); return; }
            catch (IOException) { Thread.Sleep(20); }
        }
    }

    static void Call(string sid)
    {
        string raw = Path.Combine(Dir, "agy-raw");
        string json = File.Exists(raw) ? File.ReadAllText(raw)
            : "{\"conversationId\":\"" + sid + "-sub\",\"rootConversationId\":\"" + sid + "\",\"cwd\":\"" +
              Directory.GetCurrentDirectory().Replace("\\", "\\\\") + "\",\"hookEventName\":\"PreInvocation\"}";
        var psi = new ProcessStartInfo("cmd.exe", "/c call \"" + Environment.GetEnvironmentVariable("HRT_MARK") + "\" mark agy")
        {
            UseShellExecute = false, RedirectStandardInput = true,
        };
        using (Process p = Process.Start(psi))
        {
            p.StandardInput.Write(json);
            p.StandardInput.Close();
            p.WaitForExit();
            if (p.ExitCode != 0) L("mark-failed " + sid);
        }
        L("called " + sid + " " + Process.GetCurrentProcess().Id);
    }

    static void Inner(string sid)
    {
        var psi = new ProcessStartInfo(Process.GetCurrentProcess().MainModule.FileName) { UseShellExecute = false };
        psi.EnvironmentVariables["STUB_SID"] = sid;
        psi.EnvironmentVariables["STUB_ONESHOT"] = "1";
        using (Process p = Process.Start(psi)) p.WaitForExit();
    }

    static int Main(string[] a)
    {
        string sid = Environment.GetEnvironmentVariable("STUB_SID");
        bool reopen = a.Length >= 2 && a[0] == "-r";
        if (reopen) sid = a[1];
        L("agy " + string.Join(" ", a) + " | " + Directory.GetCurrentDirectory());
        // Before the call: a Ctrl+C sent once the label shows would otherwise end the stub as a signal (0xC000013A), not as a key.
        Console.TreatControlCAsInput = true;
        if (!(reopen && File.Exists(Path.Combine(Dir, "agy-idle-" + sid))) && string.IsNullOrEmpty(Environment.GetEnvironmentVariable("STUB_NOCALL")))
            Call(sid);
        if (!string.IsNullOrEmpty(Environment.GetEnvironmentVariable("STUB_ONESHOT"))) return 0;
        L("running " + sid + " " + Process.GetCurrentProcess().Id);
        while (true)
        {
            ConsoleKeyInfo k = Console.ReadKey(true);
            if ((k.Modifiers & ConsoleModifiers.Control) != 0 && (k.Key == ConsoleKey.C || k.Key == ConsoleKey.D)) return 0;
            if (k.KeyChar == 'n') Call(File.ReadAllText(Path.Combine(Dir, "agy-next")).Trim());
            if (k.KeyChar == 'i') Inner(File.ReadAllText(Path.Combine(Dir, "agy-inner")).Trim());
            if (k.KeyChar == 'x') return 3;
        }
    }
}
'@ | Set-Content -LiteralPath $agySrc -Encoding ascii
& "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /out:$agyExe $agySrc | Out-Null
if ($LASTEXITCODE -ne 0) { Write-Host 'FATAL: agy 스텁을 컴파일하지 못했습니다'; exit 99 }

foreach ($n in 'HC_TERMINAL_ID', 'HC_TERMINAL_SOCKET', 'HC_SCOPE') { Remove-Item "Env:$n" -ErrorAction SilentlyContinue }
$env:HC_SESSION = $Session
$env:HC_HOLDER_GRACE_MS = '1000'
$env:CLAUDE_CONFIG_DIR = $H
$env:HRT_LOG = $LOG
$env:HRT_SCRIPT = $SCRIPT
$env:HRT_MARK = $MARK

function T { $enc = [Console]::OutputEncoding; [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false); try { & $hcExe @args } finally { [Console]::OutputEncoding = $enc } }
function CoreTree { $st = T server status --json 2>$null | ConvertFrom-Json; if ($st) { $st.pid; $st.holders | ForEach-Object { $_.pid } } }

$script:fails = 0
function Check([string]$Desc, $Expected, $Actual) {
    if ("$Actual" -ceq "$Expected") { Write-Host "ok   $Desc" }
    else { Write-Host "FAIL $Desc`n     기대: $Expected`n     실제: $Actual"; $script:fails++ }
}
function WaitFor([double]$__sec, [scriptblock]$__cond) {
    $__d = (Get-Date).AddSeconds($__sec)
    while (-not (& $__cond)) { if ((Get-Date) -gt $__d) { return $false }; Start-Sleep -Milliseconds 200 }
    $true
}
function OkIf([bool]$b) { if ($b) { 'ok' } else { 'no' } }
function Lines { Get-Content -LiteralPath $LOG -Encoding utf8 }
function Count([string]$s) { @((Lines) | Where-Object { $_.Contains($s) }).Count }
function InLog([string]$s) { (Count $s) -gt 0 }
function DataCount([string]$s) { if (Test-Path -LiteralPath $DATALOG) { @(Get-Content -LiteralPath $DATALOG -Encoding utf8 | Where-Object { $_.Contains($s) }).Count } else { 0 } }
function Info([string]$t) { T get $t --json | ConvertFrom-Json }
function Label([string]$t, [string]$k) { $l = (Info $t).labels; if ($l) { [string]$l."resume.$k" } else { '' } }
function LabelIs([string]$t, [string]$k, [string]$v) { (Label $t $k) -ceq $v }
function Top([string]$t) { [int](Info $t).pid }
function Addr([string]$t) { (Info $t).address }
function RcDone([string]$a, [int]$p) { [bool]((Lines) | Where-Object { $_ -match "^rc-done $a $p " }) }
function RcAgain([string]$a, [int]$p) { [bool]((Lines) | Where-Object { $_ -match "^rc-done $a (\d+) " -and [int]$Matches[1] -ne $p }) }
function StubPid([string]$sid) { $p = $null; foreach ($l in Lines) { if ($l -match "^running $([regex]::Escape($sid)) (\d+)$") { $p = [int]$Matches[1] } }; $p }
function Screen([string]$t) { (T read $t --lines 200) -join "`n" }
function Has([string]$text, [string]$s) { if ($text.Contains($s)) { '나옴' } else { '없음' } }
function Send([string]$t, [string]$text) { T send $t $text | Out-Null }
function Keys([string]$t, [string]$k) { T keys $t $k | Out-Null }
function KillPid([int]$p) { taskkill /F /PID $p 2>&1 | Out-Null }
# Force-ends the stub agent of that conversation started nth (exit code 1). Its pid is known only after its start line is logged.
function KillStub([string]$sid, [int]$nth = 1) {
    if (-not (WaitFor 20 { (Count "running $sid ") -ge $nth })) { Write-Host "FATAL: $sid 가 뜨지 않았습니다"; return }
    $p = StubPid $sid
    KillPid $p
    $null = WaitFor 10 { -not (Get-Process -Id $p -ErrorAction SilentlyContinue) }
}

function Shell([string]$name, [string[]]$opts = @()) {
    $cwd = Join-Path $D "w\$name"
    New-Item -ItemType Directory -Force $cwd | Out-Null
    T run --bg --keep --name $name --cwd $cwd @opts | Out-Null
    $a = Addr $name; $p = Top $name
    if (-not (WaitFor 40 { RcDone $a $p })) { Write-Host "FATAL: $name 셸이 뜨지 않았습니다" }
}
function Claude([string]$t, [string]$sid, [string]$extra = '') { Send $t "`$env:STUB_SID='$sid'; $extra claude" }
function Opencode([string]$t, [string]$sid) { Send $t "`$env:STUB_SID='$sid'; opencode" }
function Agy([string]$t, [string]$sid) { Send $t "`$env:STUB_SID='$sid'; agy" }
# The next model call of the stub agy in that terminal, for that conversation.
function AgyCall([string]$t, [string]$sid) { [IO.File]::WriteAllText((Join-Path $D 'agy-next'), $sid); Keys $t n }

# Runs the script outside a terminal, or as if it belonged to -Term. The person's HC_* are not passed.
function TP([string]$Term, [string]$Stdin, [string[]]$Argv) {
    $env:HC_TERMINAL_SOCKET = if ($script:TPSOCK) { $script:TPSOCK } else { $script:SOCK }
    if ($Term) { $env:HC_TERMINAL_ID = $Term } else { Remove-Item Env:HC_TERMINAL_ID -ErrorAction SilentlyContinue }
    try {
        $out = if ($Argv[0] -in 'mark', 'later') { $Stdin | & $MARK @Argv 2>&1 }
               elseif ($Stdin) { $Stdin | pwsh -NoProfile -NoLogo -File $SCRIPT @Argv 2>&1 } else { pwsh -NoProfile -NoLogo -File $SCRIPT @Argv 2>&1 }
        [pscustomobject]@{ Code = $LASTEXITCODE; Out = (($out | ForEach-Object { "$_" }) -join "`n").Trim() }
    } finally { Remove-Item Env:HC_TERMINAL_ID, Env:HC_TERMINAL_SOCKET -ErrorAction SilentlyContinue }
}

function StartCore { $script:startOut = T server start 2>&1; $LASTEXITCODE -eq 0 }
# Every process of the test core's tree (core, holders, and the shells and agents under them), as pid -> start time.
# A child counts only if it was created after its parent, as in Get-Chain of herdr-resume.ps1, so a reused pid does not.
function TreeProcs {
    $table = @{}; foreach ($p in Get-CimInstance Win32_Process -Property ProcessId, ParentProcessId, CreationDate) { $table[[int]$p.ProcessId] = $p }
    $seen = @{}; $queue = [Collections.Generic.Queue[int]]::new()
    foreach ($r in CoreTree) { $queue.Enqueue([int]$r) }
    while ($queue.Count) {
        $id = $queue.Dequeue()
        if ($seen.ContainsKey($id) -or -not $table.ContainsKey($id)) { continue }
        $seen[$id] = $table[$id].CreationDate
        foreach ($c in $table.Values) { if ([int]$c.ParentProcessId -eq $id -and $c.CreationDate -ge $table[$id].CreationDate) { $queue.Enqueue([int]$c.ProcessId) } }
    }
    $seen
}
function StillAlive($procs) {
    @($procs.Keys | Where-Object { $p = Get-Process -Id $_ -ErrorAction SilentlyContinue; $p -and [math]::Abs(($p.StartTime - $procs[$_]).TotalSeconds) -lt 1 })
}
# Stops the suite: every check after a failed loss would fail for that reason alone.
function Fatal([string]$why) { Write-Host "FATAL: $why"; $script:fails++; exit 1 }
# Like a reboot: ending the holder closes the console, and the shell and agent end with it (real Claude exits 0 then).
# Then the core is ended and started again. -Tree force-ends all three at once.
# The core is started only once every killed process is gone: on herdr-core 0.1.23 (macOS) a start right after the kill hung
# about 10 s and failed, and the next hc command then started a core without the suite's environment.
# The delayed clears an agy exit starts (herdr-resume.exe later): a stopped core does not end them on Windows either.
function LaterJobs { @(Get-CimInstance Win32_Process -Filter "Name='herdr-resume.exe'" -Property ProcessId, CommandLine | Where-Object { "$($_.CommandLine)".Contains($R) -and "$($_.CommandLine)" -match ' later ' } | ForEach-Object { [int]$_.ProcessId }) }
Add-Type -Namespace Hrt -Name Pipe -MemberDefinition '[DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] public static extern bool WaitNamedPipeW(string name, uint timeout);'
# Whether the test core's pipe answers, asked without hc, which would start a stopped core.
function PipeUp { if ([Hrt.Pipe]::WaitNamedPipeW($script:SOCK, 500)) { return $true }; [Runtime.InteropServices.Marshal]::GetLastWin32Error() -eq 121 }
# -Down keeps the core down that many seconds before starting it, and records in $script:downWoke whether its pipe came back
# meanwhile. A delayed clear outlives the loss, as it does a core crash.
function Lose([switch]$Tree, [int]$Down = 0) {
    $st = T server status --json 2>$null | ConvertFrom-Json
    $procs = TreeProcs
    # A job started with no window has a console host of its own, which lives as long as the job.
    $jobs = LaterJobs
    foreach ($p in Get-CimInstance Win32_Process -Property ProcessId, ParentProcessId) { if ($jobs -contains [int]$p.ParentProcessId) { $procs.Remove([int]$p.ProcessId) } }
    foreach ($j in $jobs) { $procs.Remove($j) }
    # -Tree ends the core on its own first, then each holder with everything under it. taskkill /T ends a tree leaves first, so
    # with the core in the tree it outlived the shells under its holder and recorded them as exited (code 1), not lost: they
    # did not come back.
    if ($Tree) {
        taskkill /F /PID $st.pid 2>&1 | Out-Null
        foreach ($h in $st.holders) { taskkill /F /T /PID $h.pid 2>&1 | Out-Null }
    }
    else {
        foreach ($h in $st.holders) { KillPid $h.pid }
        Start-Sleep -Milliseconds 300
        taskkill /F /T /PID $st.pid 2>&1 | Out-Null
    }
    if (-not (WaitFor 20 { (StillAlive $procs).Count -eq 0 })) { Fatal "끝낸 프로세스가 사라지지 않았습니다: $(Describe (StillAlive $procs)) ($(@(StillAlive $procs | ForEach-Object { (Get-CimInstance Win32_Process -Filter "ProcessId=$_").CommandLine }) -join ' / '))" }
    $script:leftAtStart = (StillAlive $procs).Count
    if ($Down) { Start-Sleep -Seconds $Down; $script:downWoke = PipeUp }
    if (-not (WaitFor 20 { StartCore })) { Fatal "코어를 다시 띄우지 못했습니다: $script:startOut" }
}
# A process's current folder, read from its PEB (64-bit layout), or $null when it cannot be read: another user's, or ended.
# RunProcs keeps who calls it narrow: opening every process for reading reaches lsass.exe, which security software treats
# as credential theft.
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
namespace Hrt {
    public static class Cwd {
        [DllImport("ntdll.dll")] static extern int NtQueryInformationProcess(IntPtr h, int c, byte[] info, int len, out int ret);
        [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(int access, bool inherit, int pid);
        [DllImport("kernel32.dll")] static extern bool ReadProcessMemory(IntPtr h, IntPtr addr, byte[] buf, IntPtr size, out IntPtr read);
        [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
        static byte[] Read(IntPtr h, long at, int n) { var b = new byte[n]; IntPtr r; return ReadProcessMemory(h, (IntPtr)at, b, (IntPtr)n, out r) ? b : null; }
        public static string Of(int pid) {
            IntPtr h = OpenProcess(0x1010, false, pid);  // PROCESS_QUERY_LIMITED_INFORMATION | PROCESS_VM_READ
            if (h == IntPtr.Zero) return null;
            try {
                var pbi = new byte[48]; int ret;
                if (NtQueryInformationProcess(h, 0, pbi, pbi.Length, out ret) != 0) return null;
                byte[] pp = Read(h, BitConverter.ToInt64(pbi, 8) + 0x20, 8);  // PEB.ProcessParameters
                if (pp == null) return null;
                byte[] p = Read(h, BitConverter.ToInt64(pp, 0), 0x48);  // RTL_USER_PROCESS_PARAMETERS up to CurrentDirectory.DosPath
                if (p == null) return null;
                byte[] s = Read(h, BitConverter.ToInt64(p, 0x40), BitConverter.ToUInt16(p, 0x38));
                return s == null ? null : Encoding.Unicode.GetString(s);
            } finally { CloseHandle(h); }
        }
    }
}
'@
# Everything a run left: the core in HC_SESSION with its holders and all under them, every process whose command line
# holds $Prefix (the stub agents and herdr-resume.exe run from the test folder), and, given $Since, every process started
# since then whose parent is gone and whose current folder is under $Prefix. A process a shell starts while the cleanup
# ends it (the profile's cmd /c exit 0, an hc call from a prompt) can miss taskkill /T, and with its console gone it never
# ends, holding its folder under w\. Each process read that way goes into $script:cwdRead. As pid -> start time.
$script:cwdRead = @{}
function RunProcs([string]$Prefix, $Since) {
    $t = TreeProcs
    $all = @(Get-CimInstance Win32_Process -Property ProcessId, ParentProcessId, CommandLine, CreationDate)
    $born = @{}; foreach ($p in $all) { $born[[int]$p.ProcessId] = $p.CreationDate }
    foreach ($p in $all) {
        if ("$($p.CommandLine)".Contains($Prefix)) { $t[[int]$p.ProcessId] = $p.CreationDate; continue }
        $parent = [int]$p.ParentProcessId
        if (-not $Since -or $p.CreationDate -lt $Since -or ($born.ContainsKey($parent) -and $born[$parent] -le $p.CreationDate)) { continue }
        $script:cwdRead[[int]$p.ProcessId] = $p.CreationDate
        if ("$([Hrt.Cwd]::Of([int]$p.ProcessId))".StartsWith($Prefix, [StringComparison]::OrdinalIgnoreCase)) { $t[[int]$p.ProcessId] = $p.CreationDate }
    }
    $t
}
function Describe($procs) { @($procs | ForEach-Object { "$_ $((Get-Process -Id $_ -ErrorAction SilentlyContinue).ProcessName)" }) -join ', ' }
# What still runs, for a FAIL line: the core of HC_SESSION with its live terminals when one answers, then every process.
function LeftNote($left) {
    if (-not $left) { return '' }
    $st = T server status --json 2>$null | ConvertFrom-Json
    $core = if ($st.pid) { "코어 $($st.pid)(살아 있는 터미널 $($st.live)개), " }
    "$($core)프로세스 $(Describe $left)"
}
# Ends what a run left. An hc call from a hook still running starts the core again once it is gone, and that core brings
# every kept terminal back as after a reboot, each shell holding its folder under w\. So every round ends all it finds,
# until two rounds a second apart find nothing. $Wake runs once, after the first round. Returns how many processes it
# ended, what still runs, what $Wake returned, and whether the core it woke still runs.
function EndRun([string]$Prefix, [scriptblock]$Wake, $Since) {
    $quiet = 0; $ended = @{}; $woke = $null; $woken = @{}; $deadline = (Get-Date).AddSeconds(60)
    while ($quiet -lt 2 -and (Get-Date) -lt $deadline) {
        $procs = RunProcs $Prefix $Since
        if ($procs.Count) {
            $quiet = 0
            foreach ($p in $procs.Keys) { $ended[$p] = 1; taskkill /F /T /PID $p 2>&1 | Out-Null }
            # A shell still ending keeps its folder under w\ as its current directory, and that folder cannot be removed yet.
            $null = WaitFor 20 { (StillAlive $procs).Count -eq 0 }
        } else { $quiet++ }
        if ($Wake) {
            $woke = & $Wake; $Wake = $null
            $c = @(CoreTree); $t = TreeProcs
            if ($c -and $t.ContainsKey([int]$c[0])) { $woken[[int]$c[0]] = $t[[int]$c[0]] }
        }
        Start-Sleep -Seconds 1
    }
    [pscustomobject]@{ Ended = $ended.Count; Left = @((RunProcs $Prefix $Since).Keys); Woke = $woke; WokeSeen = $woken.Count; WokeLeft = @(StillAlive $woken).Count }
}
function Cleanup {
    if ($Keep) { Write-Host "남겨 둠: $D (HC_SESSION=$Session)"; return }
    $state = Join-Path $env:LOCALAPPDATA "herdr-core\$Session"
    # At the end of a full run, a plain hc command wakes the core the first round ended, as such a hook does.
    $wake = if ($script:wake) { { T ls --json *> $null; $LASTEXITCODE } }
    $r = EndRun $D $wake $since
    if ($script:wake) {
        $fate = if (-not $r.WokeSeen) { '못 봄' } elseif ($r.WokeLeft) { '남음' } else { '끝남' }
        Check 'e1 정리 중 다시 뜬 코어까지 끝내 아무것도 남기지 않습니다' '0::끝남' "$($r.Woke):$(LeftNote $r.Left):$fate"
    }
    elseif ($r.Left) { Write-Host "FAIL 테스트 프로세스가 남았습니다: $(LeftNote $r.Left)"; $script:fails++ }
    if ($script:stray) {
        Check 'e2 테스트 폴더 안을 작업 폴더로 쓰는 프로세스도 정리할 때 끝냅니다' ok (OkIf $script:stray.HasExited)
        if (-not $script:stray.HasExited) { $script:stray.Kill($true) }
        Check '  e3 그때 테스트 전부터 있던 프로세스는 열어 읽지 않습니다' 0 @($script:cwdRead.Values | Where-Object { $_ -lt $since }).Count
        Check '  e4 부모가 살아 있는 프로세스도 열어 읽지 않습니다' ok (OkIf (-not $script:cwdRead.ContainsKey($script:bystander.Id)))
        $script:bystander.Kill($true)
    }
    foreach ($dir in $D, $state) {
        Remove-Item -Recurse -Force $dir -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $dir) { Write-Host "FAIL 테스트 폴더를 지우지 못했습니다: $dir"; $script:fails++ }
    }
}
# Suites before this one ran every time under the core name hrt-test, in folders hrt-hrt-test-*, so a run that could not
# clean up left them for the next. Ends that core with all under it and takes the folders away.
function Sweep {
    $old = 'hrt-test'
    $state = Join-Path $env:LOCALAPPDATA "herdr-core\$old"
    $dirs = @(Get-ChildItem -LiteralPath $Root -Directory -Filter 'hrt-hrt-test-*' | ForEach-Object FullName)
    if (Test-Path -LiteralPath $state) { $dirs += $state }
    $env:HC_SESSION = $old
    try { $r = EndRun (Join-Path $Root 'hrt-hrt-test-'); $note = LeftNote $r.Left } finally { $env:HC_SESSION = $Session }
    if (-not $r.Ended -and -not $dirs) { return }
    foreach ($dir in $dirs) { Remove-Item -Recurse -Force -LiteralPath $dir -ErrorAction SilentlyContinue }
    Write-Host "옛 테스트가 남긴 것을 지웠습니다: 프로세스 $($r.Ended)개, 폴더 $($dirs.Count)개"
    if ($r.Left) { Write-Host "FAIL 옛 테스트가 남긴 프로세스를 끝내지 못했습니다: $note"; $script:fails++ }
    foreach ($dir in $dirs) { if (Test-Path -LiteralPath $dir) { Write-Host "FAIL 옛 테스트가 남긴 폴더를 지우지 못했습니다: $dir"; $script:fails++ } }
}

Sweep
if (CoreTree) {
    Write-Host "FATAL: 코어 $Session 이 이미 떠 있습니다. 테스트는 자기가 띄운 코어에서만 돌아갑니다"
    Remove-Item -Recurse -Force -LiteralPath $D -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $D) { Write-Host "테스트 폴더를 지우지 못했습니다: $D" }
    exit 99
}

try {
    if (-not (StartCore)) { Write-Host "FATAL: 시험용 코어를 띄우지 못했습니다: $script:startOut"; exit 99 }

    # --- before a loss -----------------------------------------------------------

    $res = TP '' '{"session_id":"x","cwd":"C:\\"}' @('mark', 'claude')
    Check 'h1 Herdr 밖에서는 아무것도 하지 않고 0 으로 끝납니다' '0:' "$($res.Code):$($res.Out)"

    Shell a; $A = Addr a
    $script:SOCK = (((Lines) | Where-Object { $_ -match "^rc-done $A " } | Select-Object -First 1) -split ' ', 4)[3]
    Claude a S-A
    Check 'a1 claude 세션이 터미널에 기록됩니다' ok (OkIf (WaitFor 20 { LabelIs a session S-A }))
    Check '  a2 에이전트 종류도 기록됩니다' claude (Label a agent)
    Check '  a3 셸은 pid@시작시각으로 기록됩니다' ok (OkIf ((Label a shell) -match "^$(Top a)@\d+$"))

    $res = TP $A '{"session_id":"x","cwd":"C:\\"}' @('mark', 'claude')
    Check 'i1 훅을 띄운 Claude 를 못 찾으면 0 이 아닌 코드로 끝납니다' 비0 $(if ($res.Code -ne 0) { '비0' } else { '0' })
    Check '  i2 무엇을 못 찾았는지 말합니다' 나옴 (Has $res.Out 'Claude Code 프로세스를 찾지 못했습니다')
    Check '  i3 기록을 건드리지 않습니다' S-A (Label a session)

    $res = TP $A '' @('prompt')
    Check 'q1 종료 코드 없이 부른 prompt 는 실패합니다' 비0 $(if ($res.Code -ne 0) { '비0' } else { '0' })
    Check '  q2 기록은 남습니다' S-A (Label a session)

    Shell b
    Claude b S-B
    $null = WaitFor 20 { LabelIs b session S-B }
    Keys b ctrl+c
    Check 'b1 사람이 끝내면(코드 0) 프롬프트에서 기록이 지워집니다' ok (OkIf (WaitFor 20 { LabelIs b session '' }))
    Check '  b2 agy 가 아니면 지우기를 늦추지 않습니다' 0 (DataCount 'agy exited 0: clear later')

    Shell c @('--parent', 'a')
    Claude c S-C
    Check 'c1 hc 자식 세션도 기록됩니다' ok (OkIf (WaitFor 20 { LabelIs c session S-C }))
    # Children with a tab (a herdr.space label): one beside its live parent, one whose parent ended first, and one the person quit.
    Shell ct @('--parent', 'a', '--label', 'herdr.space=SPX')
    Claude ct S-H1; $null = WaitFor 20 { LabelIs ct session S-H1 }
    Shell po
    Shell co @('--parent', 'po', '--outlive-parent', '--label', 'herdr.space=SPX')
    Claude co S-H2; $null = WaitFor 20 { LabelIs co session S-H2 }
    T kill po | Out-Null; $null = WaitFor 10 { T rm po *> $null; $LASTEXITCODE -eq 0 }
    Check 'c2 부모가 먼저 끝나도 탭 자식은 남습니다' live ([string](Info co).state)
    Shell cq @('--parent', 'a', '--label', 'herdr.space=SPX')
    Claude cq S-H3; $null = WaitFor 20 { LabelIs cq session S-H3 }
    Keys cq ctrl+c
    Check 'c3 사람이 끝낸 탭 자식의 기록은 지워집니다' ok (OkIf (WaitFor 20 { LabelIs cq session '' }))

    Shell d1; Shell d2
    # mark labels the terminal, then tidies other terminals. The stub agent's running line is logged after mark ends.
    Claude d1 S-D; $null = WaitFor 20 { (Count 'running S-D ') -eq 1 }
    Claude d2 S-D; $null = WaitFor 20 { (Count 'running S-D ') -eq 2 }
    $D1 = Addr d1; $D2 = Addr d2
    Check 'z2 같은 대화를 다른 터미널이 기록해도 에이전트가 살아 있으면 앞 기록은 남습니다' S-D (Label d1 session)

    Shell e
    Claude e gone-E; $null = WaitFor 20 { LabelIs e session gone-E }

    # The shape of a tab the app opened with a program: pwsh -NoExit -Command "& 'claude'"
    New-Item -ItemType Directory -Force (Join-Path $D 'w\f') | Out-Null
    T run --bg --keep --name f --cwd (Join-Path $D 'w\f') pwsh.exe -NoExit -Command "`$env:STUB_SID='S-F'; & 'claude'" | Out-Null
    Check 'f1 앱이 연 에이전트 탭의 세션이 기록됩니다' ok (OkIf (WaitFor 30 { LabelIs f session S-F }))
    Keys f ctrl+c
    Check '  f2 끝나면 그 셸의 프롬프트가 기록을 지웁니다' ok (OkIf (WaitFor 20 { LabelIs f session '' }))

    Shell g
    Claude g S-G "`$env:STUB_INNER='1';"
    $null = WaitFor 30 { InLog 'inner-done' }
    Check 'g1 에이전트 안에서 띄운 claude 는 기록을 덮지 않습니다' S-G (Label g session)
    Check '  g2 그 실행도 0 으로 끝납니다' 1 (Count 'inner-done 0')

    Shell n
    $nTop = Top n
    Send n 'pwsh'
    $null = WaitFor 30 { RcAgain (Addr n) $nTop }
    # An old session file pointing at a nested shell's pid (the pid was reused): procStart differs, so it does not count as Claude.
    $nested = (((Lines) | Where-Object { $_ -match "^rc-done $(Addr n) (\d+) " -and [int]$Matches[1] -ne $nTop } | Select-Object -Last 1) -split ' ')[2]
    [IO.File]::WriteAllText((Join-Path $H "sessions\$nested.json"), "{`"pid`":$nested,`"sessionId`":`"stale`",`"procStart`":1}")
    Claude n S-N
    Check 'n0 중첩 셸에서 띄운 세션도 기록됩니다(재사용된 pid 의 남은 세션 파일은 무시)' ok (OkIf (WaitFor 20 { LabelIs n session S-N }))
    Keys n ctrl+c
    Check 'n1 중첩 셸에서 끝낸 에이전트의 기록도 지워집니다' ok (OkIf (WaitFor 20 { LabelIs n session '' }))

    # A force-ended agent (code 1): kept through the prompt and an empty Enter, cleared by the next command.
    Shell x
    Claude x S-X; $null = WaitFor 20 { LabelIs x session S-X }
    $keeps = DataCount 'keep: agent ended with 1'
    KillStub S-X
    $null = WaitFor 20 { (DataCount 'keep: agent ended with 1') -gt $keeps }
    Check 'x1 강제로 끝난 에이전트의 기록은 프롬프트에서 남습니다' S-X (Label x session)
    $keeps = DataCount 'keep: agent ended with 1'
    Keys x enter
    $null = WaitFor 20 { (DataCount 'keep: agent ended with 1') -gt $keeps }
    Check '  x2 빈 Enter 에도 남습니다' S-X (Label x session)
    Send x 'Get-Date | Out-Null'
    Check '  x3 다음 명령이 지웁니다' ok (OkIf (WaitFor 20 { LabelIs x session '' }))

    # A force-ended agent with no command after it is reopened after a loss.
    Shell w
    Claude w S-W; $null = WaitFor 20 { LabelIs w session S-W }
    KillStub S-W
    $null = WaitFor 20 { (DataCount 'keep: agent ended with 1') -gt $keeps }

    # When the same conversation is reopened in another terminal, the record of the earlier terminal whose agent ended is cleared.
    Shell z1; Shell z2
    Claude z1 S-Z; $null = WaitFor 20 { LabelIs z1 session S-Z }
    KillStub S-Z
    Start-Sleep -Seconds 2
    Claude z2 S-Z; $null = WaitFor 20 { LabelIs z2 session S-Z }
    Check 'z1 같은 대화를 다른 터미널이 기록하면 에이전트가 끝난 앞 기록은 지워집니다' ok (OkIf (WaitFor 10 { LabelIs z1 session '' }))
    # The record of a lost terminal (its shell is gone) is left alone.
    Shell z3
    T label z3 resume.agent=claude resume.session=S-Z3 "resume.cwd=$D" resume.pid=1@1 resume.shell=1@1 resume.at=1 | Out-Null
    Shell z4
    Claude z4 S-Z3; $null = WaitFor 20 { InLog 'running S-Z3 ' }
    Check 'z3 잃은 터미널에 남은 같은 대화의 기록은 그대로 둡니다' S-Z3 (Label z3 session)
    T label z3 resume.agent= resume.session= resume.cwd= resume.pid= resume.shell= resume.at= | Out-Null
    Keys z4 ctrl+c; $null = WaitFor 20 { LabelIs z4 session '' }

    Shell o
    Opencode o S-O
    Check 'o1 opencode 세션이 기록됩니다' ok (OkIf (WaitFor 20 { LabelIs o agent opencode }))
    Check '  o2 그 세션 ID 가 기록됩니다' S-O (Label o session)

    Shell k
    Claude k S-K "`$env:STUB_NOMARK='1';"
    $null = WaitFor 20 { InLog 'running S-K' }
    $res = TP '' '' @('backfill')
    Check 'k1 설치 때 채워 넣기가 돌고 있는 claude 를 기록합니다' S-K (Label k session)
    Check '  k2 채운 터미널을 알립니다' 나옴 (Has $res.Out 'claude S-K 를 기록했습니다')
    Check '  k3 이미 기록된 터미널은 그대로 둡니다' S-A (Label a session)

    # A record not made by this terminal's top program: a nested shell does not open the conversation; only the top shell does.
    Shell p; $P = Addr p; $pTop = Top p
    $pflag = Join-Path $R ("data\{0}-{1}" -f ($script:SOCK -replace '[\\/:*?"<>|]', '%'), $P)
    T label p resume.agent=claude resume.session=S-P "resume.cwd=$D\w\p" resume.pid=0 resume.shell=1@1 resume.at=1 | Out-Null
    Set-Content -LiteralPath $pflag -Value '0' -NoNewline
    Send p 'pwsh'
    $null = WaitFor 30 { RcAgain $P $pTop }
    Check 'p1 중첩 셸은 맨 위 셸이 만든 것이 아닌 기록으로 대화를 열지 않습니다' 0 (Count '--resume S-P')
    T label p resume.agent= resume.session= resume.cwd= resume.pid= resume.shell= resume.at= | Out-Null
    Remove-Item -LiteralPath $pflag -ErrorAction SilentlyContinue

    # A record this top shell made, with its agent alive: the terminal was not lost, so running the profile again
    # in that shell (. $PROFILE) must not open the conversation a second time.
    Shell q; $Q = Addr q; $qTop = Top q
    $qId = "$qTop@$((Get-Process -Id $qTop).StartTime.ToFileTimeUtc())"
    $qflag = Join-Path $R ("data\{0}-{1}" -f ($script:SOCK -replace '[\\/:*?"<>|]', '%'), $Q)
    T label q resume.agent=claude resume.session=S-Q "resume.cwd=$D\w\q" "resume.pid=$qId" "resume.shell=$qId" "resume.at=$([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds())" | Out-Null
    Set-Content -LiteralPath $qflag -Value $qId -NoNewline
    Send q '. $PROFILE'
    $null = WaitFor 30 { (Count "rc-done $Q $qTop ") -ge 2 }
    Start-Sleep -Seconds 2
    Check 'p2 잃지 않은 터미널에서 프로필을 다시 읽어도 대화를 다시 열지 않습니다' 0 (Count '--resume S-Q')
    T label q resume.agent= resume.session= resume.cwd= resume.pid= resume.shell= resume.at= | Out-Null
    Remove-Item -LiteralPath $qflag -ErrorAction SilentlyContinue

    # Two lost terminals with the same conversation: start in p lists both, then rereads each. The hc in front of the script
    # relabels q to another conversation right after the list, as a start in q may clear it and its agent record anew.
    $race = Join-Path $D 'stubs\race'
    New-Item -ItemType Directory -Force $race | Out-Null
    "@echo off`r`n`"$hcExe`" %*`r`nset rc=%ERRORLEVEL%`r`nif `"%1`"==`"ls`" `"$hcExe`" label $Q resume.session=S-R2 resume.at=9999999999999 >nul`r`nexit /b %rc%`r`n" |
        Set-Content -LiteralPath (Join-Path $race 'hc.cmd') -Encoding ascii -NoNewline
    T label p resume.agent=claude resume.session=S-R "resume.cwd=$D\w\p" resume.pid=0 resume.shell=1@1 resume.at=1 | Out-Null
    T label q resume.agent=claude resume.session=S-R "resume.cwd=$D\w\q" resume.pid=0 resume.shell=1@1 resume.at=2 | Out-Null
    $path = $env:PATH; $env:PATH = "$race;$path"
    try { $res = TP $P '' @('start', $pTop) } finally { $env:PATH = $path }
    Check 'p3 목록을 받은 뒤 다른 대화로 바뀐 터미널에는 이 대화를 넘기지 않습니다' '0:S-R:S-R2' "$($res.Code):$(Label p session):$(Label q session)"
    foreach ($t in 'p', 'q') { T label $t resume.agent= resume.session= resume.cwd= resume.pid= resume.shell= resume.at= | Out-Null }
    Remove-Item -LiteralPath $pflag -ErrorAction SilentlyContinue

    # A tab closed while its agent runs keeps no shell to delete its marker; the next agent recorded in the same core deletes it.
    # A finished terminal is still listed, and another core is not asked.
    $sockName = $script:SOCK -replace '[\\/:*?"<>|]', '%'
    function FlagOf([string]$a) { Join-Path $R ("data\{0}-{1}" -f $sockName, $a) }
    function Exists([string]$f) { if (Test-Path -LiteralPath $f) { '있음' } else { '없음' } }
    Shell j1; $J1 = Addr j1
    # The stub logs its running line once mark has returned, so the marker and the clean-up are done by then.
    Claude j1 S-J1; $null = WaitFor 20 { InLog 'running S-J1 ' }
    Check 'j1 기록한 터미널에는 마커가 있습니다' 있음 (Exists (FlagOf $J1))
    T kill j1 | Out-Null
    if (-not (WaitFor 10 { T rm j1 *> $null; $LASTEXITCODE -eq 0 })) { Write-Host 'FATAL: j1 을 지우지 못했습니다' }
    New-Item -ItemType Directory -Force (Join-Path $D 'w\jf') | Out-Null
    T run --bg --name jf --cwd (Join-Path $D 'w\jf') pwsh.exe -NoProfile -Command 'exit 0' | Out-Null; $JF = Addr jf
    Set-Content -LiteralPath (FlagOf $JF) -Value '0' -NoNewline
    # Another core whose pipe name has the same length, and one whose name starts with this one's.
    $other = Join-Path $R ("data\{0}q-{1}" -f $sockName.Substring(0, $sockName.Length - 1), $J1)
    $longer = FlagOf "2%hrt.sock-$J1"
    Set-Content -LiteralPath $other -Value '0' -NoNewline; Set-Content -LiteralPath $longer -Value '0' -NoNewline
    Set-Content -LiteralPath "$(FlagOf $J1).agy" -Value '1@1 S-J' -NoNewline; Set-Content -LiteralPath "$(FlagOf $J1).ending" -Value '1' -NoNewline
    Check '  j2 닫은 탭의 마커는 다음 기록 전까지 남아 있습니다' 있음 (Exists (FlagOf $J1))
    Shell j2
    Claude j2 S-J2; $null = WaitFor 20 { InLog 'running S-J2 ' }
    Check '  j3 다음 에이전트를 기록할 때 닫은 탭의 마커가 지워집니다' 없음 (Exists (FlagOf $J1))
    Check '  j4 있는 터미널의 마커는 남습니다' 있음 (Exists (FlagOf $A))
    Check '  j5 끝난 터미널의 마커도 남습니다' 있음 (Exists (FlagOf $JF))
    Check '  j6 다른 코어의 마커는 남습니다' 있음 (Exists $other)
    Check '  j7 이 코어의 이름으로 시작하는 다른 코어의 마커도 남습니다' 있음 (Exists $longer)
    Check '  j9 닫은 탭의 agy 기록 파일과 지우기 대기 파일도 지워집니다' '없음:없음' "$(Exists "$(FlagOf $J1).agy"):$(Exists "$(FlagOf $J1).ending")"
    # A marker that cannot be deleted: the record is still made, the same conversation's ended record in another terminal is
    # still cleared, and the failure shows.
    Shell jq
    Claude jq S-J3; $null = WaitFor 20 { InLog 'running S-J3 ' }
    KillStub S-J3
    Start-Sleep -Seconds 2
    $stuck = FlagOf 'zz9'; Set-Content -LiteralPath $stuck -Value '0' -NoNewline; (Get-Item -LiteralPath $stuck).IsReadOnly = $true
    Shell j3
    Claude j3 S-J3; $null = WaitFor 20 { InLog 'mark-failed S-J3' }
    Check '  j8 지우지 못한 마커가 있으면 기록은 마치고 실패를 알립니다' 'S-J3::1:1' "$(Label j3 session):$(Label jq session):$(Count 'mark-failed S-J3'):$(DataCount '남은 마커를 지우지 못했습니다')"
    (Get-Item -LiteralPath $stuck).IsReadOnly = $false; Remove-Item -LiteralPath $stuck
    Keys j3 ctrl+c; $null = WaitFor 20 { LabelIs j3 session '' }
    T kill j3 | Out-Null; $null = WaitFor 10 { T rm j3 *> $null; $LASTEXITCODE -eq 0 }
    T kill jq | Out-Null; $null = WaitFor 10 { T rm jq *> $null; $LASTEXITCODE -eq 0 }
    Keys j2 ctrl+c; $null = WaitFor 20 { LabelIs j2 session '' }
    Remove-Item -LiteralPath $other, $longer, (FlagOf $JF) -ErrorAction SilentlyContinue
    T kill j2 | Out-Null; $null = WaitFor 10 { T rm j2 *> $null; $LASTEXITCODE -eq 0 }; T rm jf | Out-Null

    # --- agy -----------------------------------------------------------------------

    $res = TP '' '{"rootConversationId":"x","cwd":"C:\\"}' @('mark', 'agy')
    Check 'h2 Herdr 밖에서는 agy 훅도 아무것도 하지 않고 0 으로 끝납니다' '0:' "$($res.Code):$($res.Out)"
    $env:HC_TERMINAL_ID = $A
    try { $o = '{"rootConversationId":"x","cwd":"C:\\"}' | & $MARK mark agy 2>&1; $c = $LASTEXITCODE } finally { Remove-Item Env:HC_TERMINAL_ID }
    Check '  h3 코어 소켓을 모르는 터미널에서도 그렇습니다' '0:' "$($c):$((@($o | ForEach-Object { "$_" }) -join ' ').Trim())"

    Shell ag
    Agy ag Y-G
    Check 'ag1 agy 대화가 뿌리 대화 ID 로 기록됩니다' ok (OkIf (WaitFor 20 { LabelIs ag session Y-G }))
    Check '  ag2 에이전트 종류는 agy 입니다' agy (Label ag agent)
    $null = WaitFor 20 { InLog 'running Y-G ' }
    Check '  ag3 agy 를 pid@시작시각으로 기록합니다' ok (OkIf ((Label ag pid) -match "^$(StubPid Y-G)@\d+$"))
    $at = Label ag at
    AgyCall ag Y-G
    $null = WaitFor 20 { (Count 'called Y-G ') -ge 2 }
    Check 'ag4 같은 대화의 다음 모델 호출은 기록을 다시 쓰지 않습니다' $at (Label ag at)
    AgyCall ag Y-G2
    Check 'ag5 다른 대화로 바꾸면 다음 모델 호출에 그 대화를 기록합니다' ok (OkIf (WaitFor 20 { LabelIs ag session Y-G2 }))
    [IO.File]::WriteAllText((Join-Path $D 'agy-raw'), '{"conversationId":"Y-R","cwd":"C:\\"}')
    AgyCall ag Y-R
    Check 'ag8 훅 입력에 뿌리 대화 ID 가 없으면 실패하고 기록은 그대로 둡니다' 'ok:Y-G2' "$(OkIf (WaitFor 20 { InLog 'mark-failed Y-R' })):$(Label ag session)"
    Check '  ag9 무엇이 없는지 로그에 남깁니다' ok (OkIf ((DataCount 'rootConversationId') -ge 1))
    [IO.File]::WriteAllText((Join-Path $D 'agy-raw'), '{"conversationId":"Y-B","rootConversationId":"","cwd":"C:\\"}')
    AgyCall ag Y-B
    Check '  ag10 뿌리 대화 ID 가 비어 있어도 실패하고 기록은 그대로 둡니다' 'ok:Y-G2' "$(OkIf (WaitFor 20 { InLog 'mark-failed Y-B' })):$(Label ag session)"
    Remove-Item -LiteralPath (Join-Path $D 'agy-raw')
    [IO.File]::WriteAllText((Join-Path $D 'agy-inner'), 'Y-Q')
    Keys ag i
    $null = WaitFor 20 { InLog 'called Y-Q ' }
    Check 'aq1 agy 가 띄운 agy -p 는 기록하지 않습니다' Y-G2 (Label ag session)

    $res = TP $A '{"rootConversationId":"Y-V","cwd":"C:\\"}' @('mark', 'agy')
    Check 'av1 훅 위에 agy 가 없으면 0 이 아닌 코드로 끝납니다' 비0 $(if ($res.Code -ne 0) { '비0' } else { '0' })
    Check '  av2 무엇을 못 찾았는지 말합니다' 나옴 (Has $res.Out 'agy 프로세스를 찾지 못했습니다')
    Check '  av3 기록을 건드리지 않습니다' S-A (Label a session)

    Shell ap
    Claude ap Y-PC "`$env:STUB_INNER_AGY='Y-P';"
    $null = WaitFor 20 { InLog 'called Y-P ' }
    $null = WaitFor 20 { InLog 'running Y-PC ' }
    Check 'ap1 다른 에이전트가 띄운 agy 는 기록하지 않습니다' Y-PC (Label ap session)

    Shell ah
    Send ah "`$env:HERDR_RESUME_LATER_S='5'"
    Agy ah Y-H; $null = WaitFor 20 { LabelIs ah session Y-H }
    $n = DataCount 'agy exited 0: clear later'
    Keys ah ctrl+c
    $null = WaitFor 20 { (DataCount 'agy exited 0: clear later') -gt $n }
    Check 'ah1 agy 가 0 으로 끝나도 프롬프트에서 바로 지우지 않습니다' Y-H (Label ah session)
    Keys ah enter; Start-Sleep -Seconds 1
    Check '  ah2 프롬프트가 다시 떠도 지우는 작업은 하나만 띄웁니다' 1 ((DataCount 'agy exited 0: clear later') - $n)
    Check '  ah3 몇 초 뒤에 지웁니다' ok (OkIf (WaitFor 20 { LabelIs ah session '' }))
    $AH = Addr ah; $null = WaitFor 10 { (DataCount "/$AH clear: agy exited 0") -ge 1 }
    Check '  ah4 그때 agy 기록 파일과 대기 파일도 함께 지웁니다' '없음:없음' "$(Exists "$(FlagOf $AH).agy"):$(Exists "$(FlagOf $AH).ending")"

    Shell ac
    Send ac "`$env:HERDR_RESUME_LATER_S='60'"
    Agy ac Y-C; $null = WaitFor 20 { LabelIs ac session Y-C }
    $n = DataCount 'agy exited 0: clear later'
    Keys ac ctrl+c; $null = WaitFor 20 { (DataCount 'agy exited 0: clear later') -gt $n }
    Send ac 'Get-Date | Out-Null'
    Check 'ac1 agy 가 끝난 뒤 명령을 실행하면 바로 지웁니다' ok (OkIf (WaitFor 20 { LabelIs ac session '' }))
    Check '  ac2 지울 때 agy 기록 파일도 함께 지웁니다' 없음 (Exists "$(FlagOf (Addr ac)).agy")

    Shell ae
    Send ae "`$env:HERDR_RESUME_LATER_S='1'"
    Agy ae Y-E; $null = WaitFor 20 { LabelIs ae session Y-E }; $null = WaitFor 20 { InLog 'running Y-E ' }
    Keys ae x; Start-Sleep -Seconds 4
    Check 'ae1 agy 가 0 이 아닌 코드로 끝나면 기록이 남습니다' Y-E (Label ae session)
    Send ae 'Get-Date | Out-Null'; $null = WaitFor 20 { LabelIs ae session '' }

    Shell aj; $AJ = Addr aj
    Send aj "`$env:HERDR_RESUME_LATER_S='4'"
    Agy aj Y-J; $null = WaitFor 20 { LabelIs aj session Y-J }
    $n = DataCount 'agy exited 0: clear later'
    Keys aj ctrl+c; $null = WaitFor 20 { (DataCount 'agy exited 0: clear later') -gt $n }
    Agy aj Y-J2; $null = WaitFor 20 { LabelIs aj session Y-J2 }; Start-Sleep -Seconds 6
    Check 'aj1 지우기 전에 agy 를 다시 띄우면 새 기록은 남습니다' Y-J2 (Label aj session)
    # A wait file an earlier record left (its job met a stopped core, say) does not hold back this record's clear.
    Set-Content -LiteralPath "$(FlagOf $AJ).ending" -Value '1' -NoNewline
    Keys aj ctrl+c
    Check '  aj2 앞 기록의 대기 파일이 남아 있어도 몇 초 뒤에 지웁니다' ok (OkIf (WaitFor 20 { LabelIs aj session '' }))

    Shell ax; $AX = Addr ax
    Send ax "`$env:HERDR_RESUME_LATER_S='3'"
    Agy ax Y-X; $null = WaitFor 20 { LabelIs ax session Y-X }
    $n = DataCount 'agy exited 0: clear later'
    Keys ax ctrl+c; $null = WaitFor 20 { (DataCount 'agy exited 0: clear later') -gt $n }
    T kill ax | Out-Null; $null = WaitFor 10 { T rm ax *> $null; $LASTEXITCODE -eq 0 }; Start-Sleep -Seconds 4
    Check 'ax1 지우기 전에 탭을 닫아도 지우는 작업이 오류를 남기지 않습니다' 0 (DataCount 'error: later')

    Shell az1; Shell az2
    Agy az1 Y-Z; $null = WaitFor 20 { LabelIs az1 session Y-Z }; $null = WaitFor 20 { InLog 'running Y-Z ' }
    $k = DataCount 'keep: agent ended with 3'
    Keys az1 x; $null = WaitFor 20 { (DataCount 'keep: agent ended with 3') -gt $k }
    Agy az2 Y-Z; $null = WaitFor 20 { LabelIs az2 session Y-Z }
    Check 'az1 같은 agy 대화를 다른 터미널이 기록하면 agy 가 끝난 앞 기록은 지워집니다' ok (OkIf (WaitFor 10 { LabelIs az1 session '' }))
    # ax's tab closed before its delayed clear, which left its files; the next agy record removes them.
    Check '  az2 agy 를 기록할 때 닫은 탭의 기록 파일도 지웁니다' '없음:없음' "$(Exists (FlagOf $AX)):$(Exists "$(FlagOf $AX).ending")"
    foreach ($t in 'az1', 'az2') { T kill $t | Out-Null; $null = WaitFor 10 { T rm $t *> $null; $LASTEXITCODE -eq 0 } }

    # The delayed clear asks the core's pipe alone: with no such pipe the record stays. Here hc would answer, from the test core.
    $aat = Label a at; $ash = Label a shell; $err0 = DataCount 'error: later'
    $env:HERDR_RESUME_LATER_S = '0'
    try {
        $script:TPSOCK = '\\.\pipe\herdr-core-hrt-none.sock'; $res = TP $A '' @('later', $A, $aat, $ash)
        Check 'kc1 코어 파이프가 없으면 지우는 작업이 기록을 두고 0 으로 끝납니다' '0::S-A' "$($res.Code):$($res.Out):$(Label a session)"
        $script:TPSOCK = 'C:\no-pipe.sock'; $res = TP $A '' @('later', $A, $aat, $ash)
        Check '  kc2 파이프가 아닌 소켓이면 0 이 아닌 코드로 끝나고 기록을 둡니다' '비0:나옴:S-A' "$(if ($res.Code -ne 0) { '비0' } else { '0' }):$(Has $res.Out '파이프가 아닙니다'):$(Label a session)"
        Check '  kc3 그 실패는 아무도 읽지 않는 stderr 말고 로그에도 남습니다' 1 ((DataCount 'error: later') - $err0)
    } finally { $script:TPSOCK = $null; Remove-Item Env:HERDR_RESUME_LATER_S }
    foreach ($argv in @(@('mark', 'agy', 'x'), @('later', 't1', '1'))) {
        $res = TP '' '' $argv
        Check "u4 '$($argv -join ' ')' 처럼 맞지 않게 부르면 알 수 없는 사용법이라고 말합니다" '비0:나옴' "$(if ($res.Code -ne 0) { '비0' } else { '0' }):$(Has $res.Out "알 수 없는 사용법입니다: $($argv -join ' ')")"
    }

    # kc2 and u4 left their errors on purpose.
    $err1 = DataCount 'error: later'

    # Reopened after the first loss, this one makes no model call (agy-idle) until the second.
    Shell ai
    Agy ai Y-I; $null = WaitFor 20 { LabelIs ai session Y-I }
    New-Item -ItemType File (Join-Path $D 'agy-idle-Y-I') | Out-Null

    # Ended by the person just before a core crash that keeps the core down past the delay.
    Shell ak
    Send ak "`$env:HERDR_RESUME_LATER_S='3'"
    Agy ak Y-K; $null = WaitFor 20 { LabelIs ak session Y-K }
    $n = DataCount 'agy exited 0: clear later'
    Keys ak ctrl+c; $null = WaitFor 20 { (DataCount 'agy exited 0: clear later') -gt $n }

    # --- first loss: the console closes -------------------------------------------

    $names = 'a', 'b', 'c', 'ct', 'co', 'cq', 'd1', 'd2', 'e', 'f', 'g', 'n', 'x', 'w', 'z1', 'z2', 'k', 'o'
    $old = @{}; foreach ($t in $names) { $old[$t] = Top $t }
    $clears0 = DataCount 'clear: agent exited 0'
    # The core stays down past ak's delayed clear, as after a crash.
    Lose -Down 6
    Check 'l1 코어를 다시 띄우기 전에 끝낸 프로세스가 모두 사라졌습니다' 0 $script:leftAtStart
    function Fresh([string]$t) { $null = WaitFor 30 { RcAgain (Addr $t) $old[$t] } }
    foreach ($t in 'b', 'c', 'd1', 'f', 'n', 'x', 'z1') { Fresh $t }

    Check 'r0 콘솔이 닫혀도 기록을 지우지 않습니다' $clears0 (DataCount 'clear: agent exited 0')
    Check 'r1 돌던 claude 를 같은 폴더에서 세션 ID 로 다시 엽니다' ok (OkIf (WaitFor 20 { InLog "claude --resume S-A | $D\w\a" }))
    Check '  r2 다시 열기 직전에 한 줄을 찍습니다' 나옴 (Has (Screen a) '[재개] claude --resume S-A')
    Check 'r3 사람이 끝낸 세션은 다시 열지 않습니다' 0 (Count '--resume S-B')
    Check 'r4 hc 자식은 다시 열지 않습니다' 0 (Count '--resume S-C')
    Check '  r5 자식의 기록은 남아 부모가 읽을 수 있습니다' S-C (Label c session)
    Check 'r4b 탭이 있는 hc 자식은 스스로 다시 엽니다' ok (OkIf (WaitFor 20 { InLog "claude --resume S-H1 | $D\w\ct" }))
    Check 'r4c 부모가 먼저 끝난 탭 자식도 다시 엽니다' ok (OkIf (WaitFor 20 { InLog "claude --resume S-H2 | $D\w\co" }))
    Fresh cq
    # cq's record went at its prompt (c3), so Invoke-Start never reads it: r4d holds whatever Invoke-Start does with a tab.
    # r4, r4b and r4c hold that rule.
    Check 'r4d 사람이 끝낸 탭 자식은 다시 열지 않습니다' 0 (Count '--resume S-H3')
    $null = WaitFor 20 { InLog 'claude --resume S-D' }
    Check 'r6 같은 대화가 두 곳에 있으면 한 곳에서만 엽니다' 1 (Count '--resume S-D')
    Check '  r7 나중에 기록된 터미널에서 엽니다' 1 (Count "claude --resume S-D | $D\w\d2")
    Check '  r8 다른 쪽에는 안내 한 줄을 찍습니다' 나옴 (Has (Screen d1) "[재개 안 함] 같은 대화를 $D2 에서 엽니다")
    Fresh e
    Check 'r9 대화가 없어 실패하면 오류가 화면에 남습니다' 나옴 (Has (Screen e) 'No conversation found with session ID: gone-E')
    Check '  r10 실패한 기록은 지워집니다' ok (OkIf (WaitFor 20 { LabelIs e session '' }))
    Check 'r11 앱이 연 탭에서 끝냈던 세션은 다시 열지 않습니다' 0 (Count '--resume S-F')
    $null = WaitFor 20 { InLog 'claude --resume S-G' }
    Check 'r12 에이전트 안에서 띄운 claude 가 아니라 본 세션을 엽니다' 1 (Count 'claude --resume S-G')
    Check '  r12b 안쪽 세션은 열지 않습니다' 0 (Count '--resume S-INNER')
    Check 'r13 중첩 셸에서 끝냈던 세션은 다시 열지 않습니다' 0 (Count '--resume S-N')
    Check 'r14 끝난 뒤 명령이 돈 세션은 다시 열지 않습니다' 0 (Count '--resume S-X')
    Check 'r15 강제로 끝났고 그 뒤 명령이 없던 세션은 다시 엽니다' ok (OkIf (WaitFor 20 { (Count 'claude --resume S-W') -eq 1 }))
    $null = WaitFor 20 { InLog 'claude --resume S-Z' }
    Check 'r16 다른 터미널에서 다시 연 대화는 앞 터미널에서 열지 않습니다' 1 (Count '--resume S-Z')
    Check 'r17 채워 넣은 세션도 다시 엽니다' ok (OkIf (WaitFor 20 { (Count 'claude --resume S-K') -eq 1 }))
    Check 'r19 opencode 는 opencode --session 으로 그 폴더에서 엽니다' ok (OkIf (WaitFor 20 { InLog "opencode --session S-O | $D\w\o" }))
    Check 'r18 다시 연 에이전트가 자기를 다시 기록합니다' ok (OkIf (WaitFor 20 { (Count 'running S-A') -eq 2 -and (Label a pid) -ne '0' }))

    Check 'rg1 돌던 agy 를 같은 폴더에서 agy -r 로 다시 엽니다' ok (OkIf (WaitFor 60 { InLog "agy -r Y-G2 | $D\w\ag" }))
    $null = WaitFor 20 { InLog 'running Y-G2 ' }
    Check '  rg2 다시 연 agy 가 모델을 부르면 자기 pid 로 다시 기록합니다' ok (OkIf (WaitFor 20 { (Label ag pid) -match "^$(StubPid Y-G2)@" }))
    Check 'rg3 사람이 끝내고 몇 초 지난 agy 는 다시 열지 않습니다' 0 (Count 'agy -r Y-H')
    Check 'rg4 끝난 뒤 명령으로 지운 agy 는 다시 열지 않습니다' 0 (Count 'agy -r Y-C')
    Check 'ak1 지우기 전에 코어가 멈추면 기록이 남아 그 대화를 다시 엽니다' ok (OkIf (WaitFor 60 { InLog "agy -r Y-K | $D\w\ak" }))
    Check '  ak2 지우는 작업은 멈춘 코어를 깨우지 않습니다' False $script:downWoke
    Check '  ak3 지우는 작업이 오류를 남기지 않습니다' 0 ((DataCount 'error: later') - $err1)

    # The reopened agent: force-ended, it stays even through an empty Enter; quit by the person, it is cleared.
    $null = WaitFor 20 { (Count 'running S-W') -eq 2 -and (Label w pid) -ne '0' }
    $keeps = DataCount 'keep: agent ended with 1'
    KillStub S-W 2
    $null = WaitFor 20 { (DataCount 'keep: agent ended with 1') -gt $keeps }
    Keys w enter
    Start-Sleep -Seconds 2
    Check 'y1 다시 연 에이전트가 강제로 끝나면 빈 Enter 뒤에도 기록이 남습니다' S-W (Label w session)
    $null = WaitFor 20 { (Count 'running S-K') -eq 2 -and (Label k pid) -ne '0' }
    Keys k ctrl+c
    Check 'y2 다시 연 에이전트를 사람이 끝내면 기록이 지워집니다' ok (OkIf (WaitFor 20 { LabelIs k session '' }))

    # A reopened agy that has not called its model yet, quit with 0: its delayed clear outlives the next loss.
    $null = WaitFor 60 { InLog "agy -r Y-I | $D\w\ai" }
    $null = WaitFor 20 { (Count 'running Y-I ') -ge 2 }
    Check 'ai1 다시 연 agy 는 모델을 부르기 전까지 자리 표시 기록(pid 0)을 둡니다' 0 (Label ai pid)
    $n = DataCount 'agy exited 0: clear later'
    Keys ai ctrl+c; $null = WaitFor 20 { (DataCount 'agy exited 0: clear later') -gt $n }
    Check '  ai2 그 agy 가 0 으로 끝나도 기록을 바로 지우지 않습니다' Y-I (Label ai session)
    # s9 sends a clear naming this shell once the next start has taken the record over, as one started now would.
    $AI = Addr ai; $aish = Label ai shell

    # --- second loss: everything force-ended at once --------------------------------

    foreach ($t in 'a', 'e', 'w', 'k') { $old[$t] = Top $t }
    Lose -Tree
    Check 'l2 두 번째 손실에도 끝낸 프로세스가 모두 사라진 뒤 코어를 띄웁니다' 0 $script:leftAtStart
    Check 'l3 두 번째 손실 뒤 keep 터미널은 끝난 기록이 아니라 셸로 돌아옵니다' ok (OkIf (WaitFor 30 { @('a', 'e', 'w', 'k' | Where-Object { (Info $_).state -ne 'live' }).Count -eq 0 }))
    Fresh e; Fresh k
    Check 's1 두 번째 손실에도 돌던 세션을 다시 엽니다' ok (OkIf (WaitFor 20 { (Count 'claude --resume S-A') -eq 2 }))
    Check 's2 실패해 지운 기록은 다시 시도하지 않습니다' 1 (Count '--resume gone-E')
    Check 's3 강제로 끝나 남은 다시 연 세션도 다시 엽니다' ok (OkIf (WaitFor 20 { (Count 'claude --resume S-W') -eq 2 }))
    Check 's4 사람이 끝낸 다시 연 세션은 다시 열지 않습니다' 1 (Count 'claude --resume S-K')
    # j8, ag8 and ag10 fail a mark on purpose.
    Check 's5 기록 중 실패(mark-failed)가 없습니다' 0 ((Count 'mark-failed') - (Count 'mark-failed S-J3') - (Count 'mark-failed Y-R') - (Count 'mark-failed Y-B'))
    Check 's6 다시 열 때 인자가 하나로 붙지 않습니다' 0 (Count 'bad-args')
    Check 's7 지우는 작업이 끝나기 전에 코어를 잃으면 그 agy 를 다시 엽니다' ok (OkIf (WaitFor 60 { (Count 'agy -r Y-I | ') -eq 2 }))
    $null = WaitFor 30 { -not (LaterJobs) }
    Check '  s8 그 작업은 다시 열려고 넘겨받은 기록을 지우지 않습니다' Y-I (Label ai session)
    $env:HERDR_RESUME_LATER_S = '0'
    try { $res = TP $AI '' @('later', $AI, (Label ai at), $aish) } finally { Remove-Item Env:HERDR_RESUME_LATER_S }
    Check '  s9 손실 전 셸을 가리키는 지우는 작업도 넘겨받은 기록을 지우지 않습니다' '0:Y-I' "$($res.Code):$(Label ai session)"
    $null = WaitFor 20 { (Count 'running Y-I ') -ge 3 }
    Keys ai ctrl+c
    Check '  s10 다시 연 agy 를 사람이 끝내면 몇 초 뒤에 지웁니다' ok (OkIf (WaitFor 30 { LabelIs ai session '' }))
    # For e2: outside the core's tree, with no test path in its command line and its parent gone, it is known to the run
    # only by its folder. start /b leaves it running once the cmd that started it has ended.
    $psi = [Diagnostics.ProcessStartInfo]::new('cmd.exe', '/c start "" /b cmd.exe /c ping -n 300 127.0.0.1')
    $psi.WorkingDirectory = Join-Path $D 'w\a'; $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    $starter = [Diagnostics.Process]::Start($psi); $starter.WaitForExit()
    $strayId = @(Get-CimInstance Win32_Process -Filter "ParentProcessId=$($starter.Id) AND Name='cmd.exe'" | ForEach-Object ProcessId)
    if ($strayId.Count -ne 1) { Fatal "e2 의 프로세스를 띄우지 못했습니다: $($strayId.Count)개" }
    $script:stray = Get-Process -Id $strayId[0]
    # For e4: started during the run, outside it, with its parent (this script) alive.
    $psi = [Diagnostics.ProcessStartInfo]::new('cmd.exe', '/c ping -n 300 127.0.0.1')
    $psi.WorkingDirectory = $Root; $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    $script:bystander = [Diagnostics.Process]::Start($psi)
    $script:wake = $true
} finally {
    Cleanup
    Write-Host ''
    if ($script:fails -eq 0) { Write-Host '전부 통과' } else { Write-Host "$($script:fails)건 실패" }
}
exit $script:fails
