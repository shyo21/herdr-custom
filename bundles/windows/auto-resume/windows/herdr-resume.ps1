# Reopens, in a shell brought back after its Herdr terminal was lost (reboot, logout, core crash), the Claude Code conversation that ran there.
# The record is the terminal's hc labels (resume.*). Each terminal also gets a marker file in data\ naming its agent, so the shell
# reads only that file and never calls this script in a terminal with no record.
#
#  mark claude          SessionStart hook. Reads the hook JSON from stdin
#  start <shell pid>    called by the terminal's top shell at the end of the profile. Returns the conversation to reopen as an object
#  prompt <exit code>   the prompt after an agent ended: code 0 (the person quit) clears the record
#  command              just before a command runs after an agent ended: clears the record
#  backfill             once at install: records Claude sessions already running
#
# A process is identified as "pid@start time (FILETIME)", the value Claude's session file holds as procStart. With Fast Startup the
# boot time survives a shutdown, so this replaces a boot ID; it also rejects a reused pid.
param(
    [Parameter(Position = 0)][string]$Command = '',
    [Parameter(Position = 1, ValueFromRemainingArguments = $true)][string[]]$Rest = @()
)
$ErrorActionPreference = 'Stop'

$Prefix = 'resume.'
$Keys = 'agent', 'session', 'cwd', 'pid', 'shell', 'at'
$Commands = @{ claude = @('claude', '--resume') }
$DataDir = Join-Path $PSScriptRoot 'data'
$Sessions = Join-Path $(if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $HOME '.claude' }) 'sessions'
$Utf8 = [Text.UTF8Encoding]::new($false)

function Need([string]$Name) {
    $v = [Environment]::GetEnvironmentVariable($Name)
    if (-not $v) { throw "$Name 가 없습니다" }
    $v
}

function Hc {
    $exe = (Get-Command hc -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
    if (-not $exe) { $exe = Join-Path $env:LOCALAPPDATA 'Programs\herdr-core\hc.exe' }
    # hc writes UTF-8. Read through the console code page, Korean paths break.
    $enc = [Console]::OutputEncoding
    [Console]::OutputEncoding = $Utf8
    try { $out = & $exe @args 2>&1 } finally { [Console]::OutputEncoding = $enc }
    if ($LASTEXITCODE -ne 0) { throw "hc $($args -join ' ') 가 실패했습니다: $(($out | Out-String).Trim())" }
    ($out | Where-Object { $_ -isnot [Management.Automation.ErrorRecord] }) -join "`n"
}

function Get-Term([string]$T) { Hc get $T --json | ConvertFrom-Json }

function Get-Rec($Info) {
    $r = @{}
    if ($Info.labels) {
        foreach ($p in $Info.labels.PSObject.Properties) {
            if ($p.Name.StartsWith($Prefix)) { $r[$p.Name.Substring($Prefix.Length)] = [string]$p.Value }
        }
    }
    $r
}

function Get-Ident([int]$Id) {
    if ($Id -le 0) { return $null }
    $p = Get-Process -Id $Id -ErrorAction SilentlyContinue
    if (-not $p) { return $null }
    try { "$Id@$($p.StartTime.ToFileTimeUtc())" } catch { $null }
}

function Test-Alive([string]$Ident) {
    if (-not $Ident -or $Ident -eq '0') { return $false }
    (Get-Ident ([int]($Ident -split '@')[0])) -eq $Ident
}

function Get-FlagPath([string]$T) {
    # One socket per core, and the same address can exist in another core. The rule must match profile.ps1.
    $sock = (Need HC_TERMINAL_SOCKET) -replace '[\\/:*?"<>|]', '%'
    Join-Path $DataDir "$sock-$T"
}

function Write-Log([string]$T, [string]$Msg) {
    try {
        New-Item -ItemType Directory -Force $DataDir | Out-Null
        $f = Join-Path $DataDir 'log.txt'
        if ((Test-Path -LiteralPath $f) -and (Get-Item -LiteralPath $f).Length -gt 1MB) { Move-Item -LiteralPath $f "$f.old" -Force }
        $core = ($env:HC_TERMINAL_SOCKET -split '[\\/]')[-1] -replace '^herdr-core-|\.sock$'
        [IO.File]::AppendAllText($f, ("{0:yyyy-MM-dd HH:mm:ss.fff} {1}/{2} {3}`r`n" -f (Get-Date), $core, $T, $Msg), $Utf8)
    } catch {}
}

function Write-Flag([string]$T, [string]$Agent) {
    $f = Get-FlagPath $T
    New-Item -ItemType Directory -Force (Split-Path $f) | Out-Null
    [IO.File]::WriteAllText($f, $Agent, $Utf8)
}

function Remove-Flag([string]$T) { Remove-Item -LiteralPath (Get-FlagPath $T) -ErrorAction SilentlyContinue }

function Write-Record([string]$T, [string]$Agent, [string]$Session, [string]$Cwd, [string]$AgentId, [string]$TopId) {
    $at = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    Hc label $T "${Prefix}agent=$Agent" "${Prefix}session=$Session" "${Prefix}cwd=$Cwd" "${Prefix}pid=$AgentId" "${Prefix}shell=$TopId" "${Prefix}at=$at" | Out-Null
    Write-Flag $T $AgentId
    Write-Log $T "mark $Agent $Session agent=$AgentId shell=$TopId"
}

function Clear-Record([string]$T, [string]$Why) {
    $a = @('label', $T) + @($Keys | ForEach-Object { "$Prefix$_=" })
    Hc @a | Out-Null
    Remove-Flag $T
    Write-Log $T "clear: $Why"
}

function Get-ProcTable {
    $h = @{}
    foreach ($p in Get-CimInstance Win32_Process -Property ProcessId, ParentProcessId, CreationDate) { $h[[int]$p.ProcessId] = $p }
    $h
}

function Get-Chain([int]$Start, $Table) {
    # When a parent ends first, Windows can hand its pid to another process. Stop at a "parent" created after its child.
    $seen = [Collections.Generic.List[int]]::new()
    $id = $Start
    while ($id -gt 4 -and $Table.ContainsKey($id) -and -not $seen.Contains($id)) {
        $seen.Add($id)
        $parent = [int]$Table[$id].ParentProcessId
        if (-not $Table.ContainsKey($parent) -or $Table[$parent].CreationDate -gt $Table[$id].CreationDate) { break }
        $id = $parent
    }
    , $seen
}

function Get-ClaudeSession([int]$Id) {
    # This process's session file if it is a running Claude Code. A leftover file pointing at a reused pid has a different procStart.
    $f = Join-Path $Sessions "$Id.json"
    if (-not (Test-Path -LiteralPath $f)) { return $null }
    try { $s = [IO.File]::ReadAllText($f, $Utf8) | ConvertFrom-Json } catch { return $null }
    if ($s.procStart -and "$Id@$($s.procStart)" -ne (Get-Ident $Id)) { return $null }
    $s
}

function Test-DirectUnder([int]$Owner, [int]$Top, $Chain) {
    # Whether Claude was started by the terminal's top program. Not when another Claude sits in between (a claude -p that session started).
    # Nested shells in between are fine. Windows has no foreground process group; this stands in for it.
    if ($Owner -eq $Top) { return $true }
    $i = $Chain.IndexOf($Owner)
    for ($j = $i + 1; $j -lt $Chain.Count; $j++) {
        if ($Chain[$j] -eq $Top) { return $true }
        if (Get-ClaudeSession $Chain[$j]) { return $false }
    }
    $false
}

function Test-Current($Info, $Rec) {
    # A record made by the program now at the top of the terminal means the terminal has not been lost since.
    $Rec.shell -and $Rec.shell -eq (Get-Ident ([int]$Info.pid))
}

function Invoke-Mark {
    $ms = [IO.MemoryStream]::new()
    [Console]::OpenStandardInput().CopyTo($ms)
    $hook = $Utf8.GetString($ms.ToArray()) | ConvertFrom-Json
    $t = $env:HC_TERMINAL_ID
    if (-not $t) { return }  # outside a Herdr terminal
    $table = Get-ProcTable
    $chain = Get-Chain ([int]$table[$PID].ParentProcessId) $table
    $owner = $chain | Where-Object { Get-ClaudeSession $_ } | Select-Object -First 1
    if (-not $owner) { throw "이 훅을 띄운 Claude Code 프로세스를 찾지 못했습니다($Sessions\<pid>.json 이 없습니다)" }
    $info = Get-Term $t
    $top = [int]$info.pid
    if (-not (Test-DirectUnder $owner $top $chain)) { return }
    $session = [string]$hook.session_id
    Write-Record $t 'claude' $session ([string]$hook.cwd) (Get-Ident $owner) (Get-Ident $top)
    # Clear the record of the same conversation left in another terminal once its agent has ended; kept, a conversation ended
    # here would reopen there after a reboot. The record of a lost terminal (its shell is gone) is left to start.
    foreach ($item in (Hc ls --json --label "${Prefix}session=$session" | ConvertFrom-Json).terminals) {
        if ($item.address -eq $t) { continue }
        $r = Get-Rec (Get-Term $item.address)
        if ($r.session -eq $session -and (Test-Alive $r.shell) -and $r.pid -ne '0' -and -not (Test-Alive $r.pid)) {
            Clear-Record $item.address "같은 대화를 $t 에서 다시 기록함"
        }
    }
}

function Get-Winner([string]$Session) {
    $ranked = foreach ($item in (Hc ls --json --label "${Prefix}session=$Session" | ConvertFrom-Json).terminals) {
        $r = Get-Rec (Get-Term $item.address)
        [pscustomobject]@{ At = [long]$r.at; Address = $item.address }
    }
    if (-not $ranked) { throw "${Prefix}session=$Session 를 단 터미널이 없습니다" }
    ($ranked | Sort-Object At, Address | Select-Object -Last 1).Address
}

function Invoke-Start([int]$Shell) {
    $t = Need HC_TERMINAL_ID
    $info = Get-Term $t
    $rec = Get-Rec $info
    if (-not $rec.session) { Remove-Flag $t; return }
    if ([int]$info.pid -ne $Shell) { return }  # nested shell. Only the terminal's top shell reopens
    if (Test-Current $info $rec) { return }   # not lost. An ended agent is decided by the prompt and the next command
    if ($info.parent) {
        # An hc child is reopened by its parent from the labels. Keep the labels, drop only the marker so this shell's prompt stops asking.
        Remove-Flag $t
        Write-Log $t "child of $($info.parent); left to its parent"
        return
    }
    if (-not $Commands.ContainsKey($rec.agent)) { throw "모르는 에이전트입니다: $($rec.agent)" }
    $best = Get-Winner $rec.session
    if ($best -ne $t) {
        Clear-Record $t "같은 대화를 $best 에서 엶"
        return [pscustomobject]@{ Note = "[재개 안 함] 같은 대화를 $best 에서 엽니다: $($rec.session)" }
    }
    # First turn the record into this shell's, with no live agent. If the reopen fails back to the shell, the first prompt clears it;
    # if the agent starts, it records itself again.
    Hc label $t "${Prefix}pid=0" "${Prefix}shell=$(Get-Ident $Shell)" | Out-Null
    Write-Flag $t '0'
    Write-Log $t "reopen $($rec.agent) $($rec.session) in $($rec.cwd)"
    [pscustomobject]@{ Session = $rec.session; Cwd = $rec.cwd; Command = @($Commands[$rec.agent] + $rec.session) }
}

function Get-OwnRecord([string]$T) {
    # This terminal's record. It must have been made by the program now at the top.
    $info = Get-Term $T
    $rec = Get-Rec $info
    if (-not $rec.session) { Remove-Flag $T; return $null }
    if (-not (Test-Current $info $rec)) {
        # A terminal brought back is tidied by start before its first prompt.
        throw "기록($($rec.shell))이 이 터미널의 지금 셸($($info.pid))에서 만든 것이 아닙니다"
    }
    $rec
}

function Invoke-Prompt([long]$Code) {
    $t = Need HC_TERMINAL_ID
    $rec = Get-OwnRecord $t
    if (-not $rec) { return }
    if ($rec.pid -eq '0') { Clear-Record $t 'reopen ended before the agent recorded itself'; return }
    if (Test-Alive $rec.pid) { return }
    # The person quitting gives 0. A forced end gives 1, and other abnormal ends are not 0 either: keep the record until the next command.
    if ($Code -eq 0) { Clear-Record $t 'agent exited 0' } else { Write-Log $t "keep: agent ended with $Code" }
}

function Invoke-BeforeCommand {
    $t = Need HC_TERMINAL_ID
    $rec = Get-OwnRecord $t
    if ($rec -and -not (Test-Alive $rec.pid)) { Clear-Record $t 'a command ran after the agent ended' }
}

function Invoke-Backfill {
    # Records Claude sessions running from before the feature was installed. On Windows hc's foreground is the shell, so work back from the session files.
    $table = Get-ProcTable
    $tops = @{}
    foreach ($item in (Hc ls --json | ConvertFrom-Json).terminals) {
        $info = Get-Term $item.address
        $tops[[int]$info.pid] = $info
    }
    foreach ($f in Get-ChildItem -LiteralPath $Sessions -Filter '*.json' -ErrorAction SilentlyContinue) {
        if ($f.BaseName -notmatch '^\d+$') { continue }
        $owner = [int]$f.BaseName
        $s = Get-ClaudeSession $owner
        if (-not $s) { continue }
        $chain = Get-Chain $owner $table
        $top = $chain | Where-Object { $tops.ContainsKey($_) } | Select-Object -First 1
        if (-not $top) { continue }
        $info = $tops[$top]
        $t = $info.address
        if ((Get-Rec $info).session) { "${t}: 이미 기록돼 있습니다"; continue }
        if (-not (Test-DirectUnder $owner $top $chain)) { continue }
        Write-Record $t 'claude' ([string]$s.sessionId) ([string]$s.cwd) (Get-Ident $owner) (Get-Ident $top)
        "${t}: claude $($s.sessionId) 를 기록했습니다"
    }
}

try {
    $usage = "$Command $($Rest -join ' ')".Trim()
    if ($Command -eq 'mark' -and $usage -eq 'mark claude') { Invoke-Mark }
    elseif ($Command -eq 'start' -and $Rest.Count -eq 1 -and $Rest[0] -match '^\d+$') { Invoke-Start ([int]$Rest[0]) }
    elseif ($Command -eq 'prompt') {
        if ($Rest.Count -ne 1 -or $Rest[0] -notmatch '^-?\d+$') { throw "종료 코드가 숫자가 아닙니다: $($Rest -join ' ')" }
        Invoke-Prompt ([long]$Rest[0])
    }
    elseif ($usage -eq 'command') { Invoke-BeforeCommand }
    elseif ($usage -eq 'backfill') { Invoke-Backfill }
    else { throw "알 수 없는 사용법입니다: $usage" }
} catch {
    [Console]::Error.WriteLine("herdr-resume: $($_.Exception.Message)")
    Write-Log $env:HC_TERMINAL_ID "error: $Command $($Rest -join ' '): $($_.Exception.Message)"
    exit 1
}
