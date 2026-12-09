# Notifications: the toast-custom mod, its compiled program, the registry values and the Start
# menu shortcut Windows needs. Dot-sourced by main.ps1.

function Install-Notify {
    $dir = Join-Path $script:AppHome 'mods\toast-custom'
    foreach ($f in 'main.js', 'mod.json', 'herdr-toast.cs', 'install-shortcut.ps1') {
        Install-File (Join-Path $script:Bundle "notify\toast-custom\$f") (Join-Path $dir $f) "notify/toast-custom/$f" 'toast-mod' | Out-Null
    }
    $md = Join-Path $env:WINDIR 'System32\WinMetadata'
    $fw = $script:Fw
    Build-Once (Join-Path $dir 'herdr-toast.cs') (Join-Path $dir 'herdr-toast.exe') @('/target:winexe', '/out:herdr-toast.exe',
        "/r:$md\Windows.Data.winmd", "/r:$md\Windows.UI.winmd", "/r:$md\Windows.Foundation.winmd",
        "/r:$fw\System.Runtime.WindowsRuntime.dll", "/r:$fw\System.Runtime.dll", 'herdr-toast.cs')
    $png = Join-Path $dir 'herdr.png'
    if (-not (Test-Path -LiteralPath $png)) {
        # The notification icon is Herdr's own, taken from the installed app rather than shipped.
        Add-Type -AssemblyName System.Drawing
        $icon = [System.Drawing.Icon]::ExtractIcon($script:AppExe, 0, 256)
        if (-not $icon) { throw "no icon could be read from $($script:AppExe)" }
        try { $icon.ToBitmap().Save($png, [System.Drawing.Imaging.ImageFormat]::Png) } finally { $icon.Dispose() }
        Changed "made $png from the Herdr app's icon"
    }
    Install-Registry $dir $png
    Invoke-Checked 'pwsh' @('-NoProfile', '-File', (Join-Path $dir 'install-shortcut.ps1')) | Out-Null
    Ok 'Start menu shortcut Herdr Notifier carries the app id Herdr.Notify'
    Herdr @('check', $dir) | Out-Null
    Ok 'herdr-app check passed for toast-custom'
    foreach ($a in @(@('post', 'herdr-setup-test', 'Herdr', 'herdr-custom setup test'), @('remove', 'herdr-setup-test'))) {
        $p = Start-Process -FilePath (Join-Path $dir 'herdr-toast.exe') -ArgumentList $a -Wait -PassThru
        if ($p.ExitCode -ne 0) { throw "herdr-toast.exe $($a[0]) exited $($p.ExitCode)" }
    }
    Ok 'herdr-toast.exe posted and removed a test notification'
}

# The values Windows needs to show and click Herdr's notifications, all under HKCU.
function Install-Registry([string]$Dir, [string]$Png) {
    $exe = Join-Path $Dir 'herdr-toast.exe'
    $want = [ordered]@{
        'HKCU:\Software\Classes\AppUserModelId\Herdr.Notify' = [ordered]@{ DisplayName = 'Herdr'; IconUri = $Png }
        'HKCU:\Software\Classes\herdr-toast' = [ordered]@{ '(default)' = 'URL:Herdr notification'; 'URL Protocol' = '' }
        'HKCU:\Software\Classes\herdr-toast\shell\open\command' = [ordered]@{ '(default)' = "`"$exe`" `"%1`"" }
    }
    $differs = @(foreach ($k in $want.Keys) { foreach ($n in $want[$k].Keys) {
        $v = if ($n -eq '(default)') { (Get-Item -LiteralPath $k -ErrorAction SilentlyContinue)?.GetValue('') } else { (Get-ItemProperty -LiteralPath $k -ErrorAction SilentlyContinue)?.$n }
        if ("$v" -ne $want[$k][$n] -or $null -eq $v) { "$k\$n" } } })
    if (-not $differs.Count) { Ok 'the notification registry values are set'; return }
    if (-not (Has-Consent 'registry')) {
        Stop-ForConsent 'registry' "notifications need these HKCU registry values written (no elevation): $($differs -join ', ')"
    }
    New-Item -ItemType Directory -Force -Path $script:Backup | Out-Null
    foreach ($k in 'HKCU\Software\Classes\AppUserModelId\Herdr.Notify', 'HKCU\Software\Classes\herdr-toast') {
        & reg export $k (Join-Path $script:Backup (($k -replace '[\\ ]', '_') + '.reg')) /y *> $null
    }
    foreach ($k in $want.Keys) {
        New-Item -Path $k -Force | Out-Null
        foreach ($n in $want[$k].Keys) { Set-ItemProperty -LiteralPath $k -Name $n -Value $want[$k][$n] }
    }
    Changed "wrote the notification registry values (earlier values exported to $($script:Backup))"
}
