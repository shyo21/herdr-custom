# What earlier copies of this bundle left that the current setup no longer uses. Dot-sourced by main.ps1.

$script:OldPieces = @('mods\system-toast', 'layouts\Herdr-Notification.json', 'mods\tabs-custom', 'mods\new-menu-custom')

function Remove-OldPieces {
    $left = @($script:OldPieces | ForEach-Object { Join-Path $script:AppHome $_ } | Where-Object { Test-Path -LiteralPath $_ })
    if (-not $left.Count) { Ok 'no pieces of earlier copies are left'; return }
    if (-not (Has-Consent 'old-pieces')) { Stop-ForConsent 'old-pieces' "earlier copies of this bundle left pieces Herdr-Custom no longer uses: $($left -join ', '); they would be deleted (with a backup)" }
    foreach ($p in $left) { Save-Backup $p; Remove-Item -LiteralPath $p -Recurse -Force; Changed "deleted $p (backup in $($script:Backup))" }
}
