# Tests for herdr-group.ps1 against a stand-in for the sidebar:
#   pwsh -NoProfile -File herdr-group.test.ps1
$ErrorActionPreference = 'Stop'
$client = Join-Path $PSScriptRoot 'herdr-group.ps1'
$script:passed = 0; $script:failed = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { $script:passed++; Write-Output "ok   $Name" } else { $script:failed++; Write-Output "FAIL $Name $Detail" }
}

function New-Home { $h = Join-Path ([IO.Path]::GetTempPath()) "herdr-group-test-$([guid]::NewGuid().ToString('N'))"; New-Item -ItemType Directory $h | Out-Null; $h }

# Answers every request with $Reply (JSON text) and keeps each request in seen\.
function Start-Sidebar([string]$AppHome, [string]$Reply) {
    Start-ThreadJob -ArgumentList $AppHome, $Reply -ScriptBlock {
        param($h, $reply)
        $in = Join-Path $h 'groups\requests'; $out = Join-Path $h 'groups\results'; $seen = Join-Path $h 'seen'
        New-Item -ItemType Directory -Force $seen | Out-Null
        while ($true) {
            if (Test-Path $in) {
                foreach ($f in Get-ChildItem $in -Filter '*.json') {
                    if (Test-Path (Join-Path $seen $f.Name)) { continue }
                    Copy-Item $f.FullName (Join-Path $seen $f.Name)
                    [IO.File]::WriteAllText((Join-Path $out $f.Name), $reply)
                }
            }
            Start-Sleep -Milliseconds 20
        }
    }
}

function Run-Client([string]$AppHome, [string[]]$Arguments) {
    $env:HERDR_APP_HOME = $AppHome; $env:HC_TERMINAL_ID = 't7'
    $errFile = Join-Path $AppHome 'stderr.txt'
    $out = & pwsh -NoProfile -File $client @Arguments 2>$errFile
    return @{ code = $LASTEXITCODE; out = ($out -join "`n"); err = (Get-Content $errFile -Raw -ErrorAction SilentlyContinue) }
}

function Last-Request([string]$AppHome) {
    Get-ChildItem (Join-Path $AppHome 'seen') -Filter '*.json' | Sort-Object LastWriteTime | Select-Object -Last 1 | Get-Content -Raw | ConvertFrom-Json
}

# The request carries its fields, and the answer is printed.
$h = New-Home; $job = Start-Sidebar $h '{"ok":true,"spaces":[{"id":"S","groups":[]}]}'
$r = Run-Client $h @('move', '의존성 크기', 't13h', 't12x', '--space', 'erp', '--timeout', '5')
Check 'move exits 0' ($r.code -eq 0) $r.err
$printed = $r.out | ConvertFrom-Json
Check 'the answer is printed without ok' (($printed.spaces[0].id -eq 'S') -and -not ($printed.PSObject.Properties.Name -contains 'ok')) $r.out
$q = Last-Request $h
Check 'move sends op, group, terminals, space, caller' (($q.op -eq 'move') -and ($q.group -eq '의존성 크기') -and (($q.terminals -join ',') -eq 't13h,t12x') -and ($q.space -eq 'erp') -and ($q.caller -eq 't7')) ($q | ConvertTo-Json -Compress)

$cases = @(
    @{ args = @('list', '--all'); want = @{ op = 'list'; all = $true } },
    @{ args = @('new', 'A', 't1', '--color', '#abc'); want = @{ op = 'new'; name = 'A'; terminals = 't1'; color = '#abc' } },
    @{ args = @('remove', 't1'); want = @{ op = 'remove'; terminals = 't1' } },
    @{ args = @('rename', 'A', 'B'); want = @{ op = 'rename'; name = 'A'; to = 'B' } },
    @{ args = @('color', 'A', 'ansi3'); want = @{ op = 'color'; name = 'A'; color = 'ansi3' } },
    @{ args = @('ungroup', 'A'); want = @{ op = 'ungroup'; name = 'A' } }
)
foreach ($c in $cases) {
    $r = Run-Client $h ($c.args + @('--timeout', '5'))
    $q = Last-Request $h
    $ok = $r.code -eq 0
    foreach ($k in $c.want.Keys) { if ((@($q.$k) -join ',') -ne [string]$c.want[$k]) { $ok = $false } }
    Check "$($c.args[0]) sends its fields" $ok ($q | ConvertTo-Json -Compress)
}
$r = Run-Client $h @('new', 'B', '--timeout', '5')
Check 'new without --color sends no color' (-not ((Last-Request $h).PSObject.Properties.Name -contains 'color'))
$r = Run-Client $h @('new', 'B', 't1', '--timeout', '5')
Check 'one terminal still goes as a list' ((Last-Request $h | ConvertTo-Json -Compress) -match '"terminals":\["t1"\]')
Check 'no files are left behind' (-not (Get-ChildItem (Join-Path $h 'groups\requests')) -and -not (Get-ChildItem (Join-Path $h 'groups\results')))
Stop-Job $job; Remove-Job $job -Force

# A refusal exits 1 with the sidebar's reason.
$h = New-Home; $job = Start-Sidebar $h '{"ok":false,"error":"this space already has a group \"A\""}'
$r = Run-Client $h @('new', 'A', '--timeout', '5')
Check 'a refusal exits 1' ($r.code -eq 1)
Check 'a refusal says the reason' ($r.err -match 'this space already has a group "A"') $r.err
Check 'a refusal prints nothing' ([string]::IsNullOrEmpty($r.out)) $r.out
Stop-Job $job; Remove-Job $job -Force

# No answer: exits 1, says why, takes its request back.
$h = New-Home
$r = Run-Client $h @('list', '--timeout', '0.5')
Check 'no answer exits 1' ($r.code -eq 1)
Check "no answer says why" ($r.err -match "no answer from Herdr's sidebar") $r.err
Check 'the request is taken back' (-not (Get-ChildItem (Join-Path $h 'groups\requests')))

Write-Output "$script:passed passed, $script:failed failed"
if ($script:failed) { exit 1 }
