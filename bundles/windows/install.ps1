# Installs this folder's Herdr setup on this Windows machine, or updates an earlier install.
# HANDOFF.md says when to run it and what to do when it stops:
#   powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1 [-Theme <name or file>] [-Paste yes|no] [-Yes key,key] [-Only feature,feature]
# This file runs on Windows PowerShell 5.1, which every Windows has: its one job is to make sure
# PowerShell 7 is there, then it hands over to install\main.ps1, which needs PowerShell 7. Keep it
# ASCII: 5.1 reads a script without a byte order mark in the system code page.
param(
    [string]$Theme,
    [string]$Paste,
    [string[]]$Yes = @(),
    [string[]]$Only = @()
)
$ErrorActionPreference = 'Stop'
$yesKeys = @($Yes | ForEach-Object { $_ -split ',' } | Where-Object { $_ })

function Find-Pwsh {
    $cmd = Get-Command pwsh -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    # A fresh install reaches PATH only in new processes; this is where its execution alias lives.
    $alias = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\pwsh.exe'
    if (Test-Path -LiteralPath $alias) { return $alias }
    return $null
}

$pwsh = Find-Pwsh
if (-not $pwsh) {
    if ($yesKeys -notcontains 'pwsh7') {
        Write-Output 'STOP: PowerShell 7 (pwsh) is not installed; the auto-resume shell hooks and this installer need it'
        Write-Output 'NEXT: ask the person whether to install it with winget (Microsoft''s recommended way; new Herdr tabs then open in PowerShell 7); if they agree, run again with -Yes pwsh7'
        exit 2
    }
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        Write-Output 'STOP: winget is missing, so PowerShell 7 cannot be installed from here'
        Write-Output 'NEXT: ask the person to install PowerShell 7 (https://aka.ms/PSWindows), then run again'
        exit 2
    }
    & winget install --id Microsoft.PowerShell --source winget --accept-package-agreements --accept-source-agreements
    if ($LASTEXITCODE -ne 0) {
        Write-Output "FAILED: winget install Microsoft.PowerShell exited $LASTEXITCODE"
        exit 1
    }
    $pwsh = Find-Pwsh
    if (-not $pwsh) {
        Write-Output 'FAILED: winget reported success but pwsh is not found'
        exit 1
    }
    Write-Output "changed: installed PowerShell 7 ($pwsh)"
}

$main = Join-Path $PSScriptRoot 'install\main.ps1'
$forward = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $main)
if ($Theme) { $forward += @('-Theme', $Theme) }
if ($Paste) { $forward += @('-Paste', $Paste) }
if ($yesKeys.Count) { $forward += @('-Yes', ($yesKeys -join ',')) }
if ($Only.Count) { $forward += @('-Only', (($Only | ForEach-Object { $_ -split ',' }) -join ',')) }
& $pwsh @forward
exit $LASTEXITCODE
