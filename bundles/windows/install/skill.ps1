# The agent skills: herdr at <Claude config>\skills\herdr\, and herdr-custom-update both there and at
# ~\.agents\skills\herdr-custom-update\, where Codex and Antigravity CLI read skills. Dot-sourced by
# main.ps1.

$script:Lock = Join-Path $HOME '.agents\.skill-lock.json'
# Each skill: the files it ships and the skills folders it goes into.
$script:Skills = [ordered]@{
    'herdr'               = @{ Files = @('SKILL.md'); Roots = @('claude') }
    'herdr-custom-update' = @{ Files = @('SKILL.md', 'fetch.ps1'); Roots = @('claude', 'agents') }
}

function Install-Skill {
    Remove-TuiSkill (Join-Path $script:ClaudeDir 'skills\herdr')
    $roots = @{ claude = Join-Path $script:ClaudeDir 'skills'; agents = Join-Path $HOME '.agents\skills' }
    foreach ($name in $script:Skills.Keys) {
        $s = $script:Skills[$name]
        foreach ($root in $s.Roots) { Install-SkillFolder $name $s.Files (Join-Path $roots[$root] $name) }
    }
}

function Remove-TuiSkill([string]$destDir) {
    $lock = if (Test-Path -LiteralPath $script:Lock) { Read-Json $script:Lock } else { @{ skills = @{} } }
    if (-not ($lock['skills'] -and $lock['skills'].Contains('herdr'))) { return }
    if (-not (Has-Consent 'tui-skill')) { Stop-ForConsent 'tui-skill' "$destDir holds the herdr TUI's skill (listed in $($script:Lock))" }
    Save-Backup $destDir; Save-Backup $script:Lock
    if (Test-Path -LiteralPath $destDir) { Remove-Item -LiteralPath $destDir -Recurse -Force }
    $lock['skills'].Remove('herdr')
    Write-Json $script:Lock $lock
    Changed "removed the herdr TUI skill and its entry in $($script:Lock) (backup in $($script:Backup))"
}

function Install-SkillFolder([string]$name, [string[]]$files, [string]$destDir) {
    $extra = if (Test-Path -LiteralPath $destDir) { @(Get-ChildItem -LiteralPath $destDir -Force | Where-Object { $files -notcontains $_.Name }) } else { @() }
    if ($extra.Count) {
        if (-not (Has-Consent 'skill-folder')) { Stop-ForConsent 'skill-folder' "$destDir holds files this bundle never shipped: $($extra.Name -join ', '); they would be removed (with a backup)" }
        Save-Backup $destDir
        $extra | Remove-Item -Recurse -Force
        Changed "removed $($extra.Name -join ', ') from $destDir (backup in $($script:Backup))"
    }
    foreach ($f in $files) {
        Install-File (Join-Path $script:Bundle "skill\$name\$f") (Join-Path $destDir $f) "skill/$name/$f" 'skill' | Out-Null
    }
}
