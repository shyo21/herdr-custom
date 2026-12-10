# The sheet-tabs-custom tab bar and sheet-side-custom sidebar mods, and the Herdr-Custom layout.
# Dot-sourced by main.ps1.

$script:TabbarFiles = @('main.js', 'mod.json', 'sidebar.js', 'foot-left.svg', 'foot-right.svg', 'preview.svg')
$script:SidebarFiles = @('agents.js', 'groupmenus.js', 'groups.js', 'live.js', 'main.js', 'menus.js', 'mod.json', 'sidebar.js', 'spaces.js')

function Install-Tabbar([bool]$WithPaste) {
    $dir = Join-Path $script:AppHome 'mods\sheet-tabs-custom'
    foreach ($f in $script:TabbarFiles) {
        Install-File (Join-Path $script:Bundle "tabbar\sheet-tabs-custom\$f") (Join-Path $dir $f) "tabbar/sheet-tabs-custom/$f" 'tabbar' | Out-Null
    }
    Herdr @('check', $dir) | Out-Null
    Ok 'herdr-app check passed for sheet-tabs-custom'
    Install-Sidebar
    Install-Layout $WithPaste
}

function Install-Sidebar {
    $dir = Join-Path $script:AppHome 'mods\sheet-side-custom'
    # The folders herdr-group's requests and the sidebar's answers pass through, there before the
    # mod (re)loads and starts watching.
    New-Item -ItemType Directory -Force -Path (Join-Path $script:AppHome 'groups\requests'), (Join-Path $script:AppHome 'groups\results') | Out-Null
    foreach ($f in $script:SidebarFiles) {
        Install-File (Join-Path $script:Bundle "sidebar\sheet-side-custom\$f") (Join-Path $dir $f) "sidebar/sheet-side-custom/$f" 'sidebar' | Out-Null
    }
    Install-File (Join-Path $script:Bundle 'sidebar\herdr-group.ps1') (Join-Path $dir 'herdr-group.ps1') 'sidebar/herdr-group.ps1' 'sidebar' | Out-Null
    Herdr @('check', $dir) | Out-Null
    Ok 'herdr-app check passed for sheet-side-custom'
}

# The layout with or without the Ctrl+V mod's block; the other shipped one is replaced without asking.
function Install-Layout([bool]$WithPaste) {
    $names = 'Herdr-Custom.json', 'Herdr-Custom.paste.json'
    $src = Join-Path $script:Bundle "layout\$($names[[int]$WithPaste])"
    $other = Join-Path $script:Bundle "layout\$($names[1 - [int]$WithPaste])"
    $dest = Join-Path $script:AppHome 'layouts\Herdr-Custom.json'
    # A link goes through Install-File, which replaces it only with consent: comparing what it points
    # to would leave the link, or write the shipped layout into the file it points to.
    if (Test-Link $dest) {
        Install-File $src $dest 'layout/Herdr-Custom.json' 'layout' | Out-Null
    } elseif (Test-Path -LiteralPath $dest) {
        $installed = Read-Json $dest
        if (Test-SameJson $installed (Read-Json $src)) {
            if ((Get-Sha256 $dest) -ne (Get-Sha256 $src)) { Save-Backup $dest; Copy-Over $src $dest; Changed "rewrote $dest as shipped (same layout)" }
            else { Ok "$dest is current" }
        } elseif (Test-SameJson $installed (Read-Json $other)) {
            Save-Backup $dest; Copy-Over $src $dest
            Changed "installed $dest, the layout $(if ($WithPaste) { 'with' } else { 'without' }) the Ctrl+V block"
        } else {
            if (-not (Has-Consent 'layout')) { Stop-ForConsent 'layout' "$dest differs from the layout this bundle ships. It may be an earlier install's layout or hold someone's own blocks: compare it with $src, and carry over anything the person added after the run" }
            Save-Backup $dest; Copy-Over $src $dest; Changed "installed $dest"
        }
    } else {
        Copy-Over $src $dest; Changed "installed $dest"
    }
    Herdr @('do', 'layout.switch', '{"name":"Herdr-Custom"}') | Out-Null
    $status = (Herdr @('status')) | ConvertFrom-Json
    if ($status.layout -ne 'Herdr-Custom' -or @($status.errors).Count) { throw "after switching, herdr-app status shows layout $($status.layout) and errors $($status.errors | ConvertTo-Json -Compress)" }
    Ok 'Herdr shows the Herdr-Custom layout with no errors'
}
