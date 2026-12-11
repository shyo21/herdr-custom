# Installs this bundle's Herdr setup on Windows, or updates an earlier install. Started by
# ..\install.ps1 under PowerShell 7; HANDOFF.md says when and with which options.
# Exit codes: 0 done; 2 stopped for something only the person or the agent can settle (the lines
# STOP and NEXT say what); 1 a step failed (the line FAILED says which and why).
param(
    [string]$Theme,
    [string]$Paste,
    [string]$Yes = '',
    [string]$Only = ''
)
$ErrorActionPreference = 'Stop'
# Korean output from the auto-resume scripts and file names stays readable where the agent reads it.
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$script:Bundle = Split-Path $PSScriptRoot
foreach ($f in 'common', 'app', 'skill', 'resume', 'notify', 'paste', 'tabbar', 'cleanup') { . (Join-Path $PSScriptRoot "$f.ps1") }

$features = @('app', 'font', 'settings', 'skill', 'resume', 'notify', 'paste', 'tabbar', 'cleanup')
$consents = [ordered]@{
    'pwsh7'           = 'install PowerShell 7 with winget (handled by install.ps1)'
    'herdr-update'    = 'update Herdr to 0.1.21 or newer (restarts the Herdr window)'
    'tui-skill'       = "remove the herdr TUI's skill and its skills-CLI lock entry"
    'skill-folder'    = 'remove files this bundle never shipped from a skill folder it installs'
    'skill'           = 'replace an edited file of a skill this bundle installs'
    'skill-link'      = 'replace a link at a skill folder this bundle installs with a folder of its own'
    'resume-files'    = 'replace edited auto-resume files'
    'opencode-plugin' = 'replace an edited opencode plugin'
    'toast-mod'       = 'replace an edited toast-custom mod'
    'registry'        = 'write the HKCU registry values notifications need'
    'paste-mod'       = 'replace an edited paste-custom mod'
    'remove-paste'    = 'remove the Ctrl+V paste mod'
    'tabbar'          = 'replace an edited sheet-tabs-custom mod'
    'sidebar'         = 'replace an edited sheet-side-custom mod'
    'layout'          = 'replace a Herdr-Custom layout that differs from the shipped one'
    'old-pieces'      = 'delete the mods and layout earlier copies left'
}
$script:YesKeys = @($Yes -split ',' | Where-Object { $_ })
$bad = @($script:YesKeys | Where-Object { -not $consents.Contains($_) })
if ($bad.Count) { Write-Output "FAILED: unknown -Yes key: $($bad -join ', '). Keys: $($consents.Keys -join ', ')"; exit 1 }
# PowerShell names ignore case: $only would be the [string] parameter $Only.
$runFeatures = if ($Only) { @($Only -split ',' | Where-Object { $_ }) } else { $features }
$badF = @($runFeatures | Where-Object { $features -notcontains $_ })
if ($badF.Count) { Write-Output "FAILED: unknown -Only feature: $($badF -join ', '). Features: $($features -join ', ')"; exit 1 }
if ($Paste -and $Paste -notin 'yes', 'no') { Write-Output 'FAILED: -Paste takes yes or no'; exit 1 }
$script:Theme = $Theme

$record = Join-Path $script:StateDir 'install.json'
$marks = @((Join-Path $script:AppHome 'mods\toast-custom'), (Join-Path $script:AppHome 'layouts\Herdr-Custom.json'),
    (Join-Path $script:ResumeDir 'herdr-resume.ps1'))
$earlier = (Test-Path -LiteralPath $record) -or [bool]@($marks | Where-Object { Test-Path -LiteralPath $_ }).Count
$saved = if (Test-Path -LiteralPath $record) { Read-Json $record } else { @{} }
$date = ([regex]::Match((Get-Content -LiteralPath (Join-Path $script:Bundle 'CHANGELOG.md') -Raw), '(?m)^## (\d{4}-\d{2}-\d{2})$')).Groups[1].Value
Write-Output "herdr-custom Windows bundle ${date}: $(if ($earlier) { 'update' } else { 'first install' })"
# The id build.py gave this bundle; none when it runs from a repository checkout.
$stamp = Join-Path $script:Bundle 'install\build.json'
$build = if (Test-Path -LiteralPath $stamp) { (Get-Content -LiteralPath $stamp -Raw | ConvertFrom-Json -AsHashtable)['id'] } else { $null }
if ((Test-Path -LiteralPath $stamp) -and $build -isnot [string]) { Write-Output "FAILED: $stamp names no build id; this folder is damaged, unzip the release again"; exit 1 }

try {
    # Whether the Ctrl+V mod is wanted: this run's choice, else the earlier install's, else ask.
    $withPaste = if ($Paste) { $Paste -eq 'yes' }
        elseif ($saved['paste']) { $saved['paste'] -eq 'yes' }
        elseif (Test-Path -LiteralPath (Join-Path $script:AppHome 'mods\paste-custom')) { $true }
        elseif ($runFeatures -contains 'paste' -or $runFeatures -contains 'tabbar') { Stop-Install 'the Ctrl+V image paste mod is a choice no one has made yet' 'explain it to the person as paste/DESIGN.md "Ask the person" says, then run again with -Paste yes or -Paste no' }
        else { $false }
    foreach ($f in $features) {
        if ($runFeatures -notcontains $f) { continue }
        Write-Output "== $f"
        switch ($f) {
            'app' { Install-App }
            'font' { Install-Font }
            'settings' { Install-Settings (-not $earlier) }
            'skill' { Install-Skill }
            'resume' { Install-Resume }
            'notify' { Install-Notify }
            # The paste mod goes in before the layout that runs it, and out after it.
            'paste' { if ($withPaste) { Install-PasteMod } elseif ((Confirm-PasteRemoval) -and $runFeatures -notcontains 'tabbar') { Remove-PasteMod $false } }
            'tabbar' { Install-Tabbar $withPaste; if ($withPaste) { Confirm-PasteKeys } else { Remove-PasteMod $true } }
            'cleanup' { Remove-OldPieces }
        }
    }
} catch {
    if ($_.Exception.Data.Contains('HerdrStop')) {
        Write-Output "STOP: $($_.Exception.Message)"
        Write-Output "NEXT: $($_.Exception.Data['HerdrStop'])"
        exit 2
    }
    Write-Output "FAILED: $($_.Exception.Message)"
    Write-Output ($_.ScriptStackTrace -split "`n" | Select-Object -First 3)
    exit 1
}
if ($runFeatures.Count -eq $features.Count) {
    New-Item -ItemType Directory -Force -Path $script:StateDir | Out-Null
    # No id is recorded rather than an earlier zip's: herdr-custom-update then says it cannot
    # compare, instead of comparing against what is no longer installed.
    $new = [ordered]@{ bundle = $date; paste = $(if ($withPaste) { 'yes' } else { 'no' }) }
    if ($build) { $new['build'] = $build }
    $new | ConvertTo-Json | Set-Content -LiteralPath $record -Encoding utf8NoBOM
}
if (Test-Path -LiteralPath $script:Backup) { Write-Output "backups of everything changed: $($script:Backup)" }
Write-Output 'DONE'
foreach ($t in $script:PersonTasks) { Write-Output "PERSON: $t" }
exit 0
