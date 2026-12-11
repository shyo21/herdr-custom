# Auto-resume: the scripts, the compiled record program, the PowerShell 7 profile lines, the
# Claude Code hook, the opencode plugin, the agy hook, the test suite on the installed copies, and the backfill. Dot-sourced by
# main.ps1.

function Install-Resume {
    foreach ($f in 'herdr-resume.cs', 'herdr-resume.ps1', 'profile.ps1', 'herdr-resume.test.ps1') {
        Install-File (Join-Path $script:Bundle "resume\$f") (Join-Path $script:ResumeDir $f) "resume/$f" 'resume-files' | Out-Null
    }
    New-Item -ItemType Directory -Force -Path (Join-Path $script:ResumeDir 'data') | Out-Null
    $exe = Join-Path $script:ResumeDir 'herdr-resume.exe'
    Build-Once (Join-Path $script:ResumeDir 'herdr-resume.cs') $exe @('/optimize', '/out:herdr-resume.exe', 'herdr-resume.cs')
    Install-OpencodePlugin
    $profilePath = $PROFILE.CurrentUserCurrentHost
    if ((Test-Path -LiteralPath $profilePath) -and (Select-String -LiteralPath $profilePath -SimpleMatch 'herdr-resume\profile.ps1' -Quiet)) {
        Ok "$profilePath already reads herdr-resume\profile.ps1"
    } else {
        Add-Block $profilePath '# herdr-custom: reopen agents after a reboot (keep these lines last)' @(
            '$__herdrResumeProfile = Join-Path $(if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $HOME ''.claude'' }) ''herdr-resume\profile.ps1'''
            'if (Test-Path -LiteralPath $__herdrResumeProfile) { . $__herdrResumeProfile }'
            'Remove-Variable __herdrResumeProfile')
    }
    Install-Hook $exe
    Install-AgyHook $exe
    Say 'running the auto-resume test suite on the installed copies (a few minutes)'
    New-Item -ItemType Directory -Force -Path $script:StateDir | Out-Null
    $log = Join-Path $script:StateDir 'resume-test.log'
    & pwsh -NoProfile -File (Join-Path $script:ResumeDir 'herdr-resume.test.ps1') *> $log
    if ($LASTEXITCODE -ne 0) {
        $tail = (Get-Content -LiteralPath $log -Tail 15) -join "`n"
        throw "the auto-resume suite failed; full log in ${log}:`n$tail"
    }
    Ok "auto-resume suite passed ($log)"
    # In this process: a child pwsh would print in the console's code page.
    foreach ($l in @(& (Join-Path $script:ResumeDir 'herdr-resume.ps1') backfill)) { Say "backfill: $l" }
    Tell-Person 'shells and Claude Code sessions opened before this install are covered once they are restarted (quit the agent, open a new tab, resume it)'
    Tell-Person 'one real reboot when convenient, to see the conversations come back'
}

# Claude Code runs a hook through Git Bash when Git for Windows is installed and through PowerShell
# otherwise. A path without spaces needs no quoting in either; one with spaces is quoted for the shell
# that will run it.
function Install-Hook([string]$Exe) {
    $p = $Exe.Replace('\', '/')
    $command = if ($p -notmatch ' ') { "$p mark claude" }
        elseif (Get-Command bash -ErrorAction SilentlyContinue) { "`"$p`" mark claude" }
        else { "& '$p' mark claude" }
    $path = Join-Path $script:ClaudeDir 'settings.json'
    $data = if (Test-Path -LiteralPath $path) { Read-Json $path } else { [ordered]@{} }
    if (-not $data.Contains('hooks')) { $data['hooks'] = [ordered]@{} }
    if (-not $data['hooks'].Contains('SessionStart')) { $data['hooks']['SessionStart'] = @() }
    $ours = @(foreach ($g in $data['hooks']['SessionStart']) { foreach ($h in @($g['hooks'])) { if ("$($h['command'])" -match 'herdr-resume\.(exe|ps1)' -and "$($h['command'])" -match 'mark claude') { $h } } })
    if (@($ours | Where-Object { $_['command'] -eq $command }).Count) { Ok "$path has the SessionStart hook"; return }
    if ($ours.Count) { foreach ($h in $ours) { $h['command'] = $command; $h['timeout'] = 10 } }
    else { $data['hooks']['SessionStart'] = @($data['hooks']['SessionStart']) + @([ordered]@{ matcher = '*'; hooks = @([ordered]@{ type = 'command'; command = $command; timeout = 10 }) }) }
    Write-Json $path $data
    Changed "set the SessionStart hook in $path"
}

# agy's PreInvocation hook. agy reads ~\.gemini\config\hooks.json again before each model call, so an agy already running is
# covered from its next message. agy runs the command through cmd.exe /c: "call" keeps the quotes cmd strips from a command that
# starts with one.
function Install-AgyHook([string]$Exe) {
    if (-not (Get-Command agy -ErrorAction SilentlyContinue)) { Ok 'agy is not installed; its hook is skipped'; return }
    $path = Join-Path $HOME '.gemini\config\hooks.json'
    $data = if (Test-Path -LiteralPath $path) { Read-Json $path } else { [ordered]@{} }
    $want = [ordered]@{ PreInvocation = @([ordered]@{ type = 'command'; command = "call `"$Exe`" mark agy"; timeout = 10 }) }
    if ($data.Contains('herdr-resume') -and (($data['herdr-resume'] | ConvertTo-Json -Depth 10 -Compress) -eq ($want | ConvertTo-Json -Depth 10 -Compress))) {
        Ok "$path has the agy hook"; return
    }
    $data['herdr-resume'] = $want
    Write-Json $path $data
    Changed "set the agy hook herdr-resume in $path"
}

function Install-OpencodePlugin {
    $oc = Get-Command opencode -ErrorAction SilentlyContinue
    if (-not $oc) { Ok 'opencode is not installed; its plugin is skipped'; return }
    $version = "$(& $oc.Source --version 2>$null)".Trim()
    if ($version -notmatch '(^|\s)v?2\.') { Say "skipped: the opencode plugin needs opencode 2.x, and this is $version"; return }
    $conf = Join-Path $HOME '.config\opencode'
    Install-File (Join-Path $script:Bundle 'resume\opencode\herdr-resume\tui.js') (Join-Path $conf 'herdr-resume\tui.js') 'resume/opencode/herdr-resume/tui.js' 'opencode-plugin' | Out-Null
    $cli = Join-Path $conf 'cli.json'
    $data = if (Test-Path -LiteralPath $cli) { Read-Json $cli } else { [ordered]@{} }
    $plugins = @($data['plugins'] | Where-Object { $_ })
    if ($plugins -contains './herdr-resume') { Ok "$cli lists the plugin"; return }
    $data['plugins'] = $plugins + './herdr-resume'
    Write-Json $cli $data
    Changed "added ./herdr-resume to plugins in $cli"
}
