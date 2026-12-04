# The shell side of Herdr auto-resume. Dot-sourced at the very end of $PROFILE. herdr-resume.ps1 makes the decisions.
# Runs only in the shell of a Herdr terminal with a person in front of it.
if (-not $env:HC_TERMINAL_ID -or -not $env:HC_TERMINAL_SOCKET -or [Console]::IsInputRedirected -or [Console]::IsOutputRedirected) { return }

$global:__herdrResume = @{
    Script = Join-Path $PSScriptRoot 'herdr-resume.ps1'
    # The path rule must match Get-FlagPath in herdr-resume.ps1.
    Flag   = Join-Path $PSScriptRoot ('data\{0}-{1}' -f ($env:HC_TERMINAL_SOCKET -replace '[\\/:*?"<>|]', '%'), $env:HC_TERMINAL_ID)
    # Exit code of the agent this profile reopened. Kept until the next command so an empty Enter re-prompting decides the same way.
    Exit   = $null
    Prompt = $function:prompt
}

# True when a marker file exists and the agent written in it is gone. While the agent lives, hc is not called.
function global:__herdrResumeEnded {
    $f = $global:__herdrResume.Flag
    if (-not (Test-Path -LiteralPath $f)) { return $false }
    $id = "$(Get-Content -LiteralPath $f -Raw -ErrorAction SilentlyContinue)".Trim()
    if (-not $id -or $id -eq '0') { return $true }
    $n, $start = $id -split '@', 2
    $p = Get-Process -Id ([int]$n) -ErrorAction SilentlyContinue
    -not ($p -and "$($p.StartTime.ToFileTimeUtc())" -eq $start)
}

# Runs the script inside this shell, and puts back the $LASTEXITCODE its hc calls changed.
function global:__herdrResumeRun {
    $keep = $global:LASTEXITCODE
    try { & $global:__herdrResume.Script @args } catch { [Console]::Error.WriteLine("herdr-resume: $_") }
    $global:LASTEXITCODE = $keep
}

# At every prompt: decide on an ended agent's record by its exit code. $LASTEXITCODE is read first.
function global:prompt {
    $code = $global:LASTEXITCODE
    if ($null -ne $global:__herdrResume.Exit) { $code = $global:__herdrResume.Exit }
    if ($null -ne $code -and (__herdrResumeEnded)) { __herdrResumeRun prompt $code }
    & $global:__herdrResume.Prompt
}

# Just before every command runs (PSReadLine has no such hook, so Enter is wrapped): clear an ended agent's record.
# An empty Enter runs nothing, so it is skipped. A command sent with hc send passes through here too.
try { Set-PSReadLineKeyHandler -Key Enter -BriefDescription HerdrResumeAcceptLine -Description 'Herdr 자동 재개 확인 후 AcceptLine' -ScriptBlock {
    $line = $null; $cursor = $null
    [Microsoft.PowerShell.PSConsoleReadLine]::GetBufferState([ref]$line, [ref]$cursor)
    if ($line.Trim()) {
        $global:__herdrResume.Exit = $null
        if (__herdrResumeEnded) { __herdrResumeRun command }
    }
    [Microsoft.PowerShell.PSConsoleReadLine]::AcceptLine()
} } catch { [Console]::Error.WriteLine("herdr-resume: Enter 키를 감싸지 못했습니다: $_") }

# In a shell brought back after its terminal was lost, reopen the conversation that ran then. The reopened agent inherits
# the environment of this point, so this file must be read at the very end of the profile.
if (Test-Path -LiteralPath $global:__herdrResume.Flag) {
    $keep = $global:LASTEXITCODE
    $r = $null
    try { $r = & $global:__herdrResume.Script start $PID } catch { [Console]::Error.WriteLine("herdr-resume: $_") }
    $global:LASTEXITCODE = $keep
    if ($r.Note) { Write-Host $r.Note }
    if ($r.Session) {
        Write-Host "[재개] $($r.Command -join ' ')"
        $global:LASTEXITCODE = $null
        try {
            Set-Location -LiteralPath $r.Cwd
            # Splat from a variable. Writing @(...) in place passes one array, and claude.ps1 gets the arguments as a single string.
            $argv = @($r.Command | Select-Object -Skip 1)
            & $r.Command[0] @argv
        } catch { Write-Host $_ -ForegroundColor Red }
        # A failure before it ran (a missing folder, say) leaves no code. Set 1 so the first prompt clears the record.
        $global:__herdrResume.Exit = if ($null -ne $LASTEXITCODE) { $LASTEXITCODE } else { 1 }
    }
    Remove-Variable keep, r, argv -ErrorAction SilentlyContinue
}
