# Tests for herdr-resume.ps1 and profile.ps1. Exits 0 when all pass, otherwise with the number of failures.
#
#  pwsh -NoProfile -File herdr-resume.test.ps1 [-Dir <folder holding both files>] [-Session <core name>] [-Root <work folder>] [-Keep]
#
# Runs against its own herdr-core (HC_SESSION) and its own CLAUDE_CONFIG_DIR. Shells read the real $PROFILE, whose last lines
# pick the test profile.ps1 under CLAUDE_CONFIG_DIR. A reboot is simulated by ending that core's holder and core and starting it again.
# The agent is a stub that records how it was started. The person's core and terminals are never touched.
param(
    [string]$Dir = $PSScriptRoot,
    [string]$Session = 'hrt-test',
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

$D = Join-Path $Root "hrt-$Session-$([guid]::NewGuid().ToString('N').Substring(0, 6))"
$H = Join-Path $D 'claude'
$R = Join-Path $H 'herdr-resume'
$LOG = Join-Path $D 'log'
New-Item -ItemType Directory -Force $R, (Join-Path $H 'sessions'), (Join-Path $D 'w'), (Join-Path $D 'stubs') | Out-Null
New-Item -ItemType File $LOG | Out-Null
Copy-Item (Join-Path $Dir 'herdr-resume.ps1') $R
$SCRIPT = Join-Path $R 'herdr-resume.ps1'
$DATALOG = Join-Path $R 'data\log.txt'

# Several processes write the log. On a sharing violation, write again a moment later.
$logFn = 'function __L($s) { for ($i = 0; $i -lt 100; $i++) { try { [IO.File]::AppendAllText($env:HRT_LOG, "$s`r`n"); return } catch { Start-Sleep -Milliseconds 20 } } }'

# Test profile.ps1: the stub claude and logging lines around the real profile.ps1.
# claude is started as a script, shaped like npm's claude.ps1, as the real one is. A function receives arguments differently and hides the bug.
$stub = Join-Path $D 'stubs\claude.ps1'
$launcher = Join-Path $D 'stubs\claude-launcher.ps1'
@"
& pwsh -NoProfile -NoLogo -File '$stub' `$args
exit `$LASTEXITCODE
"@ | Set-Content -LiteralPath $launcher -Encoding utf8
@"
$logFn
Set-Alias -Name claude -Value '$launcher' -Scope Global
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
if (-not $env:STUB_NOMARK) {
    @{ session_id = $sid; cwd = $here; source = 'startup' } | ConvertTo-Json -Compress | pwsh -NoProfile -NoLogo -File $env:HRT_SCRIPT mark claude
    if ($LASTEXITCODE -ne 0) { __L "mark-failed $sid" }
}
if ($env:STUB_INNER) { Start-Process pwsh -ArgumentList '-NoProfile', '-NoLogo', '-File', "$PSScriptRoot\inner.ps1" -NoNewWindow }
__L "running $sid $PID"
[Console]::TreatControlCAsInput = $true
while ($true) {
    $k = [Console]::ReadKey($true)
    if (($k.Modifiers -band [ConsoleModifiers]::Control) -and ($k.Key -eq 'C' -or $k.Key -eq 'D')) { exit 0 }
}
'@ | Set-Content -LiteralPath $stub -Encoding utf8

# Something like a claude -p an agent started with its Bash tool: not started directly by the terminal's top shell.
$logFn + "`r`n" + @'
$start = (Get-Process -Id $PID).StartTime.ToFileTimeUtc()
[IO.File]::WriteAllText("$env:CLAUDE_CONFIG_DIR\sessions\$PID.json", (@{ pid = $PID; sessionId = 'S-INNER'; cwd = 'C:\'; procStart = $start } | ConvertTo-Json -Compress))
'{"session_id":"S-INNER","cwd":"C:\\","source":"startup"}' | pwsh -NoProfile -NoLogo -File $env:HRT_SCRIPT mark claude
__L "inner-done $LASTEXITCODE"
'@ | Set-Content -LiteralPath (Join-Path $D 'stubs\inner.ps1') -Encoding utf8

foreach ($n in 'HC_TERMINAL_ID', 'HC_TERMINAL_SOCKET', 'HC_SCOPE') { Remove-Item "Env:$n" -ErrorAction SilentlyContinue }
$env:HC_SESSION = $Session
$env:HC_HOLDER_GRACE_MS = '1000'
$env:CLAUDE_CONFIG_DIR = $H
$env:HRT_LOG = $LOG
$env:HRT_SCRIPT = $SCRIPT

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

# Runs the script outside a terminal, or as if it belonged to -Term. The person's HC_* are not passed.
function TP([string]$Term, [string]$Stdin, [string[]]$Argv) {
    $env:HC_TERMINAL_SOCKET = $script:SOCK
    if ($Term) { $env:HC_TERMINAL_ID = $Term } else { Remove-Item Env:HC_TERMINAL_ID -ErrorAction SilentlyContinue }
    try {
        $out = if ($Stdin) { $Stdin | pwsh -NoProfile -NoLogo -File $SCRIPT @Argv 2>&1 } else { pwsh -NoProfile -NoLogo -File $SCRIPT @Argv 2>&1 }
        [pscustomobject]@{ Code = $LASTEXITCODE; Out = (($out | ForEach-Object { "$_" }) -join "`n").Trim() }
    } finally { Remove-Item Env:HC_TERMINAL_ID, Env:HC_TERMINAL_SOCKET -ErrorAction SilentlyContinue }
}

function StartCore { $script:startOut = T server start 2>&1; $LASTEXITCODE -eq 0 }
# Like a reboot: ending the holder closes the console, and the shell and agent end with it (real Claude exits 0 then).
# Then the core is ended and started again. -Tree force-ends all three at once.
function Lose([switch]$Tree) {
    $st = T server status --json 2>$null | ConvertFrom-Json
    if ($Tree) { foreach ($p in CoreTree) { taskkill /F /T /PID $p 2>&1 | Out-Null } }
    else {
        foreach ($h in $st.holders) { KillPid $h.pid }
        Start-Sleep -Milliseconds 300
        taskkill /F /T /PID $st.pid 2>&1 | Out-Null
    }
    if (-not (WaitFor 20 { StartCore })) { Write-Host "FATAL: 코어를 다시 띄우지 못했습니다: $script:startOut" }
}
function Cleanup {
    if ($Keep) { Write-Host "남겨 둠: $D (HC_SESSION=$Session)"; return }
    foreach ($p in CoreTree) { taskkill /F /T /PID $p 2>&1 | Out-Null }
    Start-Sleep -Milliseconds 500
    Remove-Item -Recurse -Force $D -ErrorAction SilentlyContinue
    Remove-Item -Recurse -Force (Join-Path $env:LOCALAPPDATA "herdr-core\$Session") -ErrorAction SilentlyContinue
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

    Shell c @('--parent', 'a')
    Claude c S-C
    Check 'c1 hc 자식 세션도 기록됩니다' ok (OkIf (WaitFor 20 { LabelIs c session S-C }))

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

    # --- first loss: the console closes -------------------------------------------

    $names = 'a', 'b', 'c', 'd1', 'd2', 'e', 'f', 'g', 'n', 'x', 'w', 'z1', 'z2', 'k'
    $old = @{}; foreach ($t in $names) { $old[$t] = Top $t }
    $clears0 = DataCount 'clear: agent exited 0'
    Lose
    function Fresh([string]$t) { $null = WaitFor 30 { RcAgain (Addr $t) $old[$t] } }
    foreach ($t in 'b', 'c', 'd1', 'f', 'n', 'x', 'z1') { Fresh $t }

    Check 'r0 콘솔이 닫혀도 기록을 지우지 않습니다' $clears0 (DataCount 'clear: agent exited 0')
    Check 'r1 돌던 claude 를 같은 폴더에서 세션 ID 로 다시 엽니다' ok (OkIf (WaitFor 20 { InLog "claude --resume S-A | $D\w\a" }))
    Check '  r2 다시 열기 직전에 한 줄을 찍습니다' 나옴 (Has (Screen a) '[재개] claude --resume S-A')
    Check 'r3 사람이 끝낸 세션은 다시 열지 않습니다' 0 (Count '--resume S-B')
    Check 'r4 hc 자식은 다시 열지 않습니다' 0 (Count '--resume S-C')
    Check '  r5 자식의 기록은 남아 부모가 읽을 수 있습니다' S-C (Label c session)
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
    Check 'r18 다시 연 에이전트가 자기를 다시 기록합니다' ok (OkIf (WaitFor 20 { (Count 'running S-A') -eq 2 -and (Label a pid) -ne '0' }))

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

    # --- second loss: everything force-ended at once --------------------------------

    foreach ($t in 'a', 'e', 'w', 'k') { $old[$t] = Top $t }
    Lose -Tree
    Fresh e; Fresh k
    Check 's1 두 번째 손실에도 돌던 세션을 다시 엽니다' ok (OkIf (WaitFor 20 { (Count 'claude --resume S-A') -eq 2 }))
    Check 's2 실패해 지운 기록은 다시 시도하지 않습니다' 1 (Count '--resume gone-E')
    Check 's3 강제로 끝나 남은 다시 연 세션도 다시 엽니다' ok (OkIf (WaitFor 20 { (Count 'claude --resume S-W') -eq 2 }))
    Check 's4 사람이 끝낸 다시 연 세션은 다시 열지 않습니다' 1 (Count 'claude --resume S-K')
    Check 's5 기록 중 실패(mark-failed)가 없습니다' 0 (Count 'mark-failed')
    Check 's6 다시 열 때 인자가 하나로 붙지 않습니다' 0 (Count 'bad-args')
} finally {
    Write-Host ''
    if ($script:fails -eq 0) { Write-Host '전부 통과' } else { Write-Host "$($script:fails)건 실패" }
    Cleanup
}
exit $script:fails
