# The agent skills, herdr and herdr-custom-update, each at <Claude config>\skills\<name>\ and at ~\.agents\skills\<name>\, where
# Codex and Antigravity CLI read skills. Both are real copies: a skills folder that is a link would put these files wherever it
# points. Dot-sourced by main.ps1.

$script:Lock = Join-Path $HOME '.agents\.skill-lock.json'
# Each skill: the files it ships and the skills folders it goes into.
$script:Skills = [ordered]@{
    'herdr'               = @{ Files = @('SKILL.md'); Roots = @('claude', 'agents') }
    'herdr-custom-update' = @{ Files = @('SKILL.md', 'fetch.ps1'); Roots = @('claude', 'agents') }
}

function Install-Skill {
    $roots = @{ claude = Join-Path $script:ClaudeDir 'skills'; agents = Join-Path $HOME '.agents\skills' }
    Remove-TuiSkill @((Join-Path $roots['claude'] 'herdr'), (Join-Path $roots['agents'] 'herdr'))
    foreach ($name in $script:Skills.Keys) {
        $s = $script:Skills[$name]
        foreach ($root in $s.Roots) { Install-SkillFolder $name $s.Files (Join-Path $roots[$root] $name) }
    }
}

# Removes a file or a folder, or only the link where $Path is one: Remove-Item -Recurse on a link can empty what it points to.
function Remove-SkillPath([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if (-not $item) { return }
    if (Test-Link $Path) {
        if ($item.PSIsContainer) { [IO.Directory]::Delete($Path) } else { [IO.File]::Delete($Path) }
    }
    elseif ($item.PSIsContainer) { Remove-Item -LiteralPath $Path -Recurse -Force }
    else { Remove-Item -LiteralPath $Path -Force }
}

# The skills CLI keeps the TUI's skill at ~\.agents\skills\herdr and links agents' folders to it.
function Remove-TuiSkill([string[]]$destDirs) {
    $lock = if (Test-Path -LiteralPath $script:Lock) { Read-Json $script:Lock } else { @{ skills = @{} } }
    if (-not ($lock['skills'] -and $lock['skills'].Contains('herdr'))) { return }
    $held = @($destDirs | Where-Object { Get-Item -LiteralPath $_ -Force -ErrorAction SilentlyContinue })
    $where = if ($held.Count) { ", in $($held -join ', ')" } else { '' }
    if (-not (Has-Consent 'tui-skill')) { Stop-ForConsent 'tui-skill' "the herdr TUI's skill is installed (listed in $($script:Lock)$where)" }
    foreach ($d in $held) { Save-Backup $d; Remove-SkillPath $d }
    Save-Backup $script:Lock
    $lock['skills'].Remove('herdr')
    Write-Json $script:Lock $lock
    Changed "removed the herdr TUI skill$where and its entry in $($script:Lock) (backup in $($script:Backup))"
}

function Install-SkillFolder([string]$name, [string[]]$files, [string]$destDir) {
    if (Test-Link $destDir) {
        $target = (Get-Item -LiteralPath $destDir -Force).Target
        if (-not (Has-Consent 'skill-link')) { Stop-ForConsent 'skill-link' "$destDir is a link to $target; it would become a folder of its own with this bundle's files (what it shows now is backed up)" }
        Save-Backup $destDir
        Remove-SkillPath $destDir
        Changed "replaced the link $destDir with a folder (backup in $($script:Backup))"
    }
    $extra = if (Test-Path -LiteralPath $destDir) { @(Get-ChildItem -LiteralPath $destDir -Force | Where-Object { $files -notcontains $_.Name }) } else { @() }
    if ($extra.Count) {
        if (-not (Has-Consent 'skill-folder')) { Stop-ForConsent 'skill-folder' "$destDir holds files this bundle never shipped: $($extra.Name -join ', '); they would be removed (with a backup)" }
        Save-Backup $destDir
        foreach ($e in $extra) { Remove-SkillPath $e.FullName }
        Changed "removed $($extra.Name -join ', ') from $destDir (backup in $($script:Backup))"
    }
    foreach ($f in $files) {
        Install-File (Join-Path $script:Bundle "skill\$name\$f") (Join-Path $destDir $f) "skill/$name/$f" 'skill' | Out-Null
    }
}
