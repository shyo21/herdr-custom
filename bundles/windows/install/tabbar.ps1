# The sheet-tabs-custom tab bar mod and the Herdr-Custom layout. Dot-sourced by main.ps1.

$script:TabbarFiles = @('main.js', 'mod.json', 'sidebar.js', 'foot-left.svg', 'foot-right.svg', 'preview.svg')

function Install-Tabbar([bool]$WithPaste) {
    $dir = Join-Path $script:AppHome 'mods\sheet-tabs-custom'
    foreach ($f in $script:TabbarFiles) {
        Install-File (Join-Path $script:Bundle "tabbar\sheet-tabs-custom\$f") (Join-Path $dir $f) "tabbar/sheet-tabs-custom/$f" 'tabbar' | Out-Null
    }
    Herdr @('check', $dir) | Out-Null
    Ok 'herdr-app check passed for sheet-tabs-custom'
    Install-Layout $WithPaste
}

# The layout with or without the Ctrl+V mod's block; the other shipped one is replaced without asking.
function Install-Layout([bool]$WithPaste) {
    $names = 'Herdr-Custom.json', 'Herdr-Custom.paste.json'
    $src = Join-Path $script:Bundle "layout\$($names[[int]$WithPaste])"
    $other = Join-Path $script:Bundle "layout\$($names[1 - [int]$WithPaste])"
    $dest = Join-Path $script:AppHome 'layouts\Herdr-Custom.json'
    if (Test-Path -LiteralPath $dest) {
        $installed = Read-Json $dest
        if (Test-SameJson $installed (Read-Json $src)) {
            if ((Get-Sha256 $dest) -ne (Get-Sha256 $src)) { Save-Backup $dest; Copy-Item -LiteralPath $src -Destination $dest -Force; Changed "rewrote $dest as shipped (same layout)" }
            else { Ok "$dest is current" }
        } elseif (Test-SameJson $installed (Read-Json $other)) {
            Save-Backup $dest; Copy-Item -LiteralPath $src -Destination $dest -Force
            Changed "installed $dest, the layout $(if ($WithPaste) { 'with' } else { 'without' }) the Ctrl+V block"
        } else {
            if (-not (Has-Consent 'layout')) { Stop-ForConsent 'layout' "$dest differs from the layout this bundle ships. It may be an earlier install's layout or hold someone's own blocks: compare it with $src, and carry over anything the person added after the run" }
            Save-Backup $dest; Copy-Item -LiteralPath $src -Destination $dest -Force; Changed "installed $dest"
        }
    } else {
        New-Item -ItemType Directory -Force -Path (Split-Path $dest) | Out-Null
        Copy-Item -LiteralPath $src -Destination $dest; Changed "installed $dest"
    }
    Herdr @('do', 'layout.switch', '{"name":"Herdr-Custom"}') | Out-Null
    $status = (Herdr @('status')) | ConvertFrom-Json
    if ($status.layout -ne 'Herdr-Custom' -or @($status.errors).Count) { throw "after switching, herdr-app status shows layout $($status.layout) and errors $($status.errors | ConvertTo-Json -Compress)" }
    Ok 'Herdr shows the Herdr-Custom layout with no errors'
}
