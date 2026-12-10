# Finds the latest herdr-custom release for Windows and tells whether it differs from the install.
# Prints INSTALLED, RELEASE and TEMP lines as it learns them, then one result line: CURRENT (nothing
# to install, the download removed), NEW <bundle folder> (exit 0), or FAILED (exit 1, nothing
# installed). SKILL.md beside this file says what to do with each. Needs PowerShell 7, as the
# bundle's installer does.
$ErrorActionPreference = 'Stop'
# The tests point this at a local server.
$Api = if ($env:HERDR_CUSTOM_UPDATE_API) { $env:HERDR_CUSTOM_UPDATE_API } else { 'https://api.github.com/repos/shyo21/herdr-custom/releases/latest' }
$Top = 'herdr-app-handoff-windows'
$Record = Join-Path $env:LOCALAPPDATA 'herdr-custom\install.json'
$DateRx = '^\d{4}-\d{2}-\d{2}$'

function Fail([string]$Why) { throw [Management.Automation.RuntimeException]::new("FAILED-REASON:$Why") }

# The message of an exception and of each exception inside it: the outer one alone often says only
# that sending the request failed.
function Get-Reason([Exception]$E) {
    $parts = @()
    for ($x = $E; $null -ne $x; $x = $x.InnerException) { if ($parts -notcontains $x.Message) { $parts += $x.Message } }
    return $parts -join ' / '
}

function Get-Bytes([string]$Url, [string]$Accept) {
    $h = @{ Accept = $Accept; 'User-Agent' = 'herdr-custom-update' }
    try {
        $r = Invoke-WebRequest -Uri $Url -Headers $h -TimeoutSec 60 -UseBasicParsing
    } catch [Microsoft.PowerShell.Commands.HttpResponseException] {
        $body = "$($_.ErrorDetails.Message)"
        if ($body.Length -gt 300) { $body = $body.Substring(0, 300) }
        Fail "GitHub answered $([int]$_.Exception.Response.StatusCode) for ${Url}: $body"
    } catch {
        Fail "could not reach ${Url}: $(Get-Reason $_.Exception)"
    }
    if ($r.Content -is [byte[]]) { return , $r.Content }
    return , [Text.Encoding]::UTF8.GetBytes($r.Content)
}

function Get-Installed {
    if (-not (Test-Path -LiteralPath $Record)) {
        Fail "no install record at ${Record}: herdr-custom was not installed here by its installer. Install it from the release zip by hand (its HANDOFF.md)"
    }
    try { $rec = Get-Content -LiteralPath $Record -Raw | ConvertFrom-Json -AsHashtable } catch { Fail "$Record is not JSON ($($_.Exception.Message)); show it to the person" }
    $date = if ($rec -is [Collections.IDictionary]) { $rec['bundle'] } else { $null }
    $build = if ($rec -is [Collections.IDictionary]) { $rec['build'] } else { $null }
    if (-not ($date -is [string] -and $date -match $DateRx)) { Fail "$Record names no bundle date; show it to the person" }
    if ($build -isnot [string]) {
        Fail "$Record has no build id: the install came from a repository checkout or an unbuilt folder, so what is installed cannot be compared with a release. Install the latest release zip by hand (its HANDOFF.md)"
    }
    return $date, $build
}

function Get-Release {
    $raw = [Text.Encoding]::UTF8.GetString((Get-Bytes $Api 'application/vnd.github+json'))
    try { $rel = $raw | ConvertFrom-Json -AsHashtable } catch { Fail "GitHub's answer for $Api is not JSON ($($_.Exception.Message))" }
    $tag = if ($rel -is [Collections.IDictionary]) { $rel['tag_name'] } else { $null }
    if (-not ($tag -is [string] -and $tag -match $DateRx)) { Fail "the latest release's tag '$tag' is not a date" }
    foreach ($a in @($rel['assets'])) {
        if ($a -and $a['name'] -eq "$Top.zip") {
            $digest = "$($a['digest'])"
            if (-not $digest.StartsWith('sha256:')) { Fail "GitHub gave no SHA-256 for $Top.zip of release $tag" }
            $url = $a['browser_download_url']
            if ($url -isnot [string]) { Fail "GitHub gave no download address for $Top.zip of release $tag" }
            return $tag, $url, $digest.Substring(7).ToLowerInvariant()
        }
    }
    Fail "release $tag has no $Top.zip"
}

# The release's build id, or $null for a release from before build ids.
function Get-BuildId([string]$Bundle) {
    if (-not (Test-Path -LiteralPath $Bundle -PathType Container)) { Fail "the zip holds no $Top folder" }
    $stamp = Join-Path $Bundle 'install\build.json'
    if (-not (Test-Path -LiteralPath $stamp)) { return $null }
    try { $b = (Get-Content -LiteralPath $stamp -Raw | ConvertFrom-Json -AsHashtable)['id'] } catch { Fail "$stamp is not a build record ($($_.Exception.Message))" }
    if ($b -isnot [string]) { Fail "$stamp names no build id" }
    return $b
}

function Invoke-Fetch {
    $date, $build = Get-Installed
    Write-Output "INSTALLED: $date"
    $tag, $url, $want = Get-Release
    Write-Output "RELEASE: $tag"
    if ([string]::CompareOrdinal($date, $tag) -gt 0) {
        Write-Output "CURRENT: the installed bundle $date is newer than the latest release $tag"
        return
    }
    $data = Get-Bytes $url 'application/octet-stream'
    $got = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($data)).ToLowerInvariant()
    if ($got -ne $want) { Fail "the downloaded $Top.zip has SHA-256 $got, GitHub published $want; nothing was unzipped" }
    $temp = Join-Path ([IO.Path]::GetTempPath()) ("herdr-custom-update-" + [Guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Path $temp | Out-Null
    try {
        $zip = Join-Path $temp "$Top.zip"
        [IO.File]::WriteAllBytes($zip, $data)
        try { Expand-Archive -LiteralPath $zip -DestinationPath $temp } catch { Fail "the downloaded $Top.zip does not unzip: $($_.Exception.Message)" }
        Remove-Item -LiteralPath $zip
        $bundle = Join-Path $temp $Top
        $theirs = Get-BuildId $bundle
        # A release from before build ids: only the date tells it apart.
        $newer = if ($theirs) { $theirs -ne $build } else { [string]::CompareOrdinal($tag, $date) -gt 0 }
        if (-not $newer) {
            Remove-Item -LiteralPath $temp -Recurse -Force
            Write-Output "CURRENT: release $tag is what is installed"
            return
        }
    } catch {
        Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
        throw
    }
    Write-Output "TEMP: $temp"
    Write-Output "NEW: $bundle"
}

try {
    Invoke-Fetch
    exit 0
} catch {
    $m = $_.Exception.Message
    if ($m.StartsWith('FAILED-REASON:')) { Write-Output "FAILED: $($m.Substring(14))" } else { Write-Output "FAILED: $m" }
    exit 1
}
