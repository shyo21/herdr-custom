# The skill at <Claude config>\skills\herdr\. Dot-sourced by main.ps1.

$script:Lock = Join-Path $HOME '.agents\.skill-lock.json'

function Install-Skill {
    $destDir = Join-Path $script:ClaudeDir 'skills\herdr'
    $lock = if (Test-Path -LiteralPath $script:Lock) { Read-Json $script:Lock } else { @{ skills = @{} } }
    if ($lock['skills'] -and $lock['skills'].Contains('herdr')) {
        if (-not (Has-Consent 'tui-skill')) { Stop-ForConsent 'tui-skill' "$destDir holds the herdr TUI's skill (listed in $($script:Lock))" }
        Save-Backup $destDir; Save-Backup $script:Lock
        if (Test-Path -LiteralPath $destDir) { Remove-Item -LiteralPath $destDir -Recurse -Force }
        $lock['skills'].Remove('herdr')
        Write-Json $script:Lock $lock
        Changed "removed the herdr TUI skill and its entry in $($script:Lock) (backup in $($script:Backup))"
    }
    $extra = if (Test-Path -LiteralPath $destDir) { @(Get-ChildItem -LiteralPath $destDir -Force | Where-Object Name -ne 'SKILL.md') } else { @() }
    if ($extra.Count) {
        if (-not (Has-Consent 'skill-folder')) { Stop-ForConsent 'skill-folder' "$destDir holds files this bundle never shipped: $($extra.Name -join ', '); they would be removed (with a backup)" }
        Save-Backup $destDir
        $extra | Remove-Item -Recurse -Force
        Changed "removed $($extra.Name -join ', ') from $destDir (backup in $($script:Backup))"
    }
    Install-File (Join-Path $script:Bundle 'skill\herdr\SKILL.md') (Join-Path $destDir 'SKILL.md') 'skill/herdr/SKILL.md' 'skill' | Out-Null
}
