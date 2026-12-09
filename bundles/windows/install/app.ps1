# The Herdr app and core, the font, and app settings. Dot-sourced by main.ps1.

$script:Presets = @('graphite', 'ink', 'moss', 'paper')
$script:FontZip = 'https://github.com/ryanoasis/nerd-fonts/releases/latest/download/D2Coding.zip'

function Install-App {
    if (-not (Test-Path -LiteralPath $script:AppExe)) {
        & powershell -NoProfile -ExecutionPolicy Bypass -Command 'irm https://releases.herdr.dev/app/install.ps1 | iex'
        if ($LASTEXITCODE -ne 0) { throw "Herdr's installer exited $LASTEXITCODE" }
        if (-not (Test-Path -LiteralPath $script:AppExe)) {
            Stop-Install "Herdr's installer finished but $($script:AppExe) does not exist" 'the app is installed somewhere this bundle does not know; report it (FEEDBACK.md)'
        }
        Changed 'installed the Herdr app'
        Stop-Install 'the Herdr app was just installed' 'ask the person to open Herdr once (it sets up herdr-core and hc), then run again'
    }
    $have = Get-HerdrVersion
    if ($have -lt $script:MinHerdr) {
        if (-not (Has-Consent 'herdr-update')) {
            Stop-ForConsent 'herdr-update' "Herdr $have is older than $($script:MinHerdr), which this setup needs. Updating restarts the Herdr window; terminals keep running"
        }
        Update-Herdr $have
    } else {
        Ok "Herdr $have"
    }
    Install-HcPath
}

function Get-HerdrVersion {
    $text = (Herdr @('--version')).Trim()
    return [version]($text -split '\s+')[-1]
}

# Herdr's own update: check, download, restart into it. Each step is refused until the one before
# it has finished, so each is retried for a while.
function Update-Herdr($Have) {
    foreach ($step in @(@('app.check_updates', 60), @('app.download_update', 300), @('app.update', 300))) {
        $deadline = (Get-Date).AddSeconds($step[1])
        while ($true) {
            $out = & $script:AppExe do $step[0] 2>&1 | Out-String
            if ($LASTEXITCODE -eq 0) { break }
            # Before 0.1.21 there is no download command: those versions download by themselves.
            if ($step[0] -eq 'app.download_update' -and $out -match 'unknown command') { break }
            if ((Get-Date) -gt $deadline) { throw "herdr-app do $($step[0]) kept failing: $($out.Trim())" }
            Start-Sleep -Seconds 3
        }
    }
    $deadline = (Get-Date).AddMinutes(3)
    while ($true) {
        $ok = $false
        try { $v = Get-HerdrVersion; & $script:AppExe status *> $null; $ok = $v -ge $script:MinHerdr -and $LASTEXITCODE -eq 0 } catch { $ok = $false }
        if ($ok) { break }
        if ((Get-Date) -gt $deadline) { throw 'Herdr did not come back on a new enough version within 3 minutes' }
        Start-Sleep -Seconds 3
    }
    Changed "updated Herdr from $Have to $(Get-HerdrVersion)"
}

# The shells Herdr starts find hc through the user's PATH.
function Install-HcPath {
    $hc = Get-Command hc -ErrorAction SilentlyContinue
    $coreDir = Join-Path $env:LOCALAPPDATA 'Programs\herdr-core'
    if (-not $hc -and -not (Test-Path -LiteralPath (Join-Path $coreDir 'hc.exe'))) {
        Stop-Install 'hc (herdr-core) is not installed' 'ask the person to open Herdr once (it sets up herdr-core and hc), then run again'
    }
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    $machinePath = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $dirs = @(($userPath, $machinePath) -join ';' -split ';' | Where-Object { $_ } | ForEach-Object { $_.TrimEnd('\') })
    $hcDir = if ($hc) { Split-Path $hc.Source } else { $coreDir }
    if ($dirs -contains $hcDir.TrimEnd('\')) { Ok "hc is on PATH ($hcDir)"; return }
    Say "old user PATH: $userPath"
    [Environment]::SetEnvironmentVariable('Path', ($(if ($userPath) { "$userPath;" } else { '' }) + $hcDir), 'User')
    $env:Path = "$env:Path;$hcDir"
    Changed "added $hcDir to the user PATH"
    Tell-Person 'quit and reopen Herdr so its new terminals get the PATH with hc'
}

function Install-Font {
    $keys = @('HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Fonts', 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts')
    foreach ($k in $keys) {
        $props = Get-ItemProperty -LiteralPath $k -ErrorAction SilentlyContinue
        # Nerd Fonts names the patched D2Coding "D2Koding".
        if ($props -and @($props.PSObject.Properties.Name | Where-Object { $_ -match '^D2[CK]oding.*Nerd' }).Count) { Ok 'D2Coding Nerd Font is installed'; return }
    }
    $tmp = Join-Path $script:StateDir 'font'
    if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $tmp | Out-Null
    $zip = Join-Path $tmp 'D2Coding.zip'
    Invoke-WebRequest -Uri $script:FontZip -OutFile $zip
    Expand-Archive -LiteralPath $zip -DestinationPath (Join-Path $tmp 'x')
    $dir = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Fonts'
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $files = @(Get-ChildItem -LiteralPath (Join-Path $tmp 'x') -Recurse -Include *.ttf)
    if (-not $files.Count) { throw "the Nerd Fonts D2Coding.zip held no .ttf files" }
    foreach ($f in $files) {
        $dest = Join-Path $dir $f.Name
        Copy-Item -LiteralPath $f.FullName -Destination $dest -Force
        New-ItemProperty -Path $keys[0] -Name "$($f.BaseName) (TrueType)" -Value $dest -PropertyType String -Force | Out-Null
    }
    Remove-Item -LiteralPath $tmp -Recurse -Force
    Changed "installed D2Coding Nerd Font for this user ($($files.Count) files)"
    Tell-Person 'restart Herdr: it reads the font list only when it starts'
}

function Install-Settings([bool]$FirstInstall) {
    $path = Join-Path $script:AppHome 'settings.json'
    if (-not (Test-Path -LiteralPath $path)) { Stop-Install "$path does not exist" 'ask the person to open Herdr once, then run again' }
    $data = Read-Json $path
    $before = $data | ConvertTo-Json -Depth 100
    $snippet = Read-Json (Join-Path $script:Bundle 'settings\settings-snippet.json')
    foreach ($k in $snippet.Keys) { if ($FirstInstall -or -not $data.Contains($k)) { $data[$k] = $snippet[$k] } }
    if ($script:Theme) { $data['theme'] = Resolve-Theme $script:Theme }
    elseif (-not $data.Contains('theme')) {
        Stop-Install 'no theme is set and none was chosen' 'ask the person which theme they want (HANDOFF.md "Theme"), then run again with -Theme <name or file>'
    }
    if (($data | ConvertTo-Json -Depth 100) -ne $before) { Write-Json $path $data; Changed "merged the bundle's settings into $path" }
    else { Ok "$path has the bundle's settings" }
}

# A preset name, the bundle's example (vira-graphene), a theme already in themes\, or a path to a
# theme file the agent made from the person's terminal theme.
function Resolve-Theme([string]$Choice) {
    $themes = Join-Path $script:AppHome 'themes'
    if ($Choice -eq 'vira-graphene') { Copy-Theme (Join-Path $script:Bundle 'settings\themes\vira-graphene.json') $themes; return $Choice }
    if ($script:Presets -contains $Choice -or (-not [IO.Path]::GetExtension($Choice) -and (Test-Path -LiteralPath (Join-Path $themes "$Choice.json")))) { return $Choice }
    if ($Choice.EndsWith('.json') -and (Test-Path -LiteralPath $Choice)) {
        Read-Json $Choice | Out-Null
        Copy-Theme (Resolve-Path -LiteralPath $Choice).Path $themes
        return [IO.Path]::GetFileNameWithoutExtension($Choice)
    }
    Stop-Install "-Theme $Choice is neither a preset ($($script:Presets -join ', ')), vira-graphene, a theme in themes\, nor a .json file" 'run again with one of those'
}

function Copy-Theme([string]$Src, [string]$Themes) {
    $dest = Join-Path $Themes (Split-Path $Src -Leaf)
    if ((Test-Path -LiteralPath $dest) -and (Get-Sha256 $dest) -eq (Get-Sha256 $Src)) { return }
    Save-Backup $dest
    New-Item -ItemType Directory -Force -Path $Themes | Out-Null
    Copy-Item -LiteralPath $Src -Destination $dest -Force
    Changed "installed theme $dest"
}
