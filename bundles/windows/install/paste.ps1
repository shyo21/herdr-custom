# The optional Ctrl+V image paste mod and the keys.json lines it needs. Dot-sourced by main.ps1.

function Install-PasteMod {
    $dir = Join-Path $script:AppHome 'mods\paste-custom'
    $keysPath = Join-Path $script:AppHome 'keys.json'
    $keys = Read-Json $keysPath
    $terminal = $keys['terminal']; $globalKeys = $keys['global']; $section = $keys['layout:Herdr-Custom']
    $done = $globalKeys -and $globalKeys['ctrl-v'] -eq 'terminal.paste_image' -and $section -and $section['ctrl-v'] -eq 'paste-custom.paste' -and -not ($terminal -and $terminal.Contains('ctrl-v'))
    if ($done) { Ok "$keysPath has the Ctrl+V lines" }
    elseif ($terminal -and $terminal['ctrl-v'] -eq 'terminal.paste_image' -and -not ($globalKeys -and $globalKeys.Contains('ctrl-v')) -and -not $section) {
        $terminal.Remove('ctrl-v')
        $globalKeys['ctrl-v'] = 'terminal.paste_image'
        $keys['layout:Herdr-Custom'] = [ordered]@{ 'ctrl-v' = 'paste-custom.paste' }
        Write-Json $keysPath $keys
        Changed "moved Ctrl+V in $keysPath as the paste mod needs"
    } else {
        Stop-Install "Ctrl+V in $keysPath is not Herdr's default (terminal: $($terminal['ctrl-v']), global: $($globalKeys['ctrl-v']), layout:Herdr-Custom: $($section['ctrl-v'])): the person changed it" 'ask the person what Ctrl+V should do, set keys.json as paste/DESIGN.md "Install" step 1 says, then run again'
    }
    foreach ($f in 'main.js', 'keys.js', 'rebase.js', 'mod.json') {
        Install-File (Join-Path $script:Bundle "paste\paste-custom\$f") (Join-Path $dir $f) "paste/paste-custom/$f" 'paste-mod' | Out-Null
    }
    Herdr @('check', $dir) | Out-Null
    Ok 'herdr-app check passed for paste-custom'
}

# The mod records Herdr's default keys when it first runs: keys.json is moved aside and put back.
function Confirm-PasteKeys {
    $aside = Join-Path $script:AppHome 'keys.json.paste-custom'
    $deadline = (Get-Date).AddSeconds(20)
    while ((Test-Path -LiteralPath $aside) -and (Get-Date) -lt $deadline) { Start-Sleep -Milliseconds 500 }
    if (Test-Path -LiteralPath $aside) { throw "$aside is still there 20 seconds after the switch: the paste mod did not put keys.json back" }
    Ok 'the paste mod recorded Herdr''s default keys and kept keys.json'
}

# Asked before anything changes, since the removal also rewrites keys.json and the layout.
function Confirm-PasteRemoval {
    if (-not (Test-Path -LiteralPath (Join-Path $script:AppHome 'mods\paste-custom'))) { return $false }
    if (-not (Has-Consent 'remove-paste')) { Stop-ForConsent 'remove-paste' "the Ctrl+V paste mod is installed and -Paste no was given; it would be removed and Ctrl+V put back to Herdr's default" }
    return $true
}

function Remove-PasteMod([bool]$LayoutDone) {
    $dir = Join-Path $script:AppHome 'mods\paste-custom'
    if (-not (Test-Path -LiteralPath $dir)) { return }
    # The layout's paste-watch block has to go before the mod it runs.
    if (-not $LayoutDone) { Install-Layout $false }
    $keysPath = Join-Path $script:AppHome 'keys.json'
    $keys = Read-Json $keysPath
    if ($keys['layout:Herdr-Custom']) { $keys.Remove('layout:Herdr-Custom') }
    if ($keys['global'] -and $keys['global']['ctrl-v'] -eq 'terminal.paste_image') { $keys['global'].Remove('ctrl-v') }
    if (-not $keys['terminal']) { $keys['terminal'] = [ordered]@{} }
    $keys['terminal']['ctrl-v'] = 'terminal.paste_image'
    # Back to the text Herdr ships when no other key differs, so Herdr updates keys.json again.
    $recorded = (Read-Json (Join-Path $script:AppHome 'shared.json'))['paste-custom.keys']
    $base = if ($recorded) { $recorded['base'] }
    if ($base -and (Test-SameJson $keys ($base | ConvertFrom-Json -AsHashtable))) {
        Save-Backup $keysPath
        [IO.File]::WriteAllText($keysPath, $base)
    } else { Write-Json $keysPath $keys }
    Save-Backup $dir
    Remove-Item -LiteralPath $dir -Recurse -Force
    Changed "removed the paste mod and put Ctrl+V back in $keysPath (backup in $($script:Backup))"
}
