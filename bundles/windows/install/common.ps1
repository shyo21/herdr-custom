# What every feature of the Windows installer shares: paths, backups, JSON edits, shipped-file
# checks, and the two ways a step ends early (a stop for the agent, a failure for a defect).
# Dot-sourced by main.ps1; PowerShell 7.

$script:AppHome = Join-Path $HOME '.config\herdr-app'
$script:ClaudeDir = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $HOME '.claude' }
$script:ResumeDir = Join-Path $script:ClaudeDir 'herdr-resume'
$script:StateDir = Join-Path $env:LOCALAPPDATA 'herdr-custom'
$script:AppExe = Join-Path $env:LOCALAPPDATA 'Programs\herdr-app\herdr-app.exe'
$script:MinHerdr = [version]'0.1.21'
$script:Backup = Join-Path $HOME ("herdr-backup-" + (Get-Date -Format 'yyyy-MM-dd'))
$script:Saved = @{}
$script:PersonTasks = [System.Collections.Generic.List[string]]::new()
$script:Fw = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319'

# A stop carries what to do next in Data['HerdrStop']; main.ps1 tells it from a failure by that key.
function Stop-Install([string]$Reason, [string]$Needs) {
    $e = [System.Exception]::new($Reason)
    $e.Data['HerdrStop'] = $Needs
    throw $e
}
function Stop-ForConsent([string]$Key, [string]$Reason) {
    Stop-Install $Reason "ask the person; if they agree, run again with -Yes $Key"
}
# Straight to the console: Write-Output inside a function would become part of its return value.
function Say([string]$Line) { [Console]::Out.WriteLine($Line) }
function Ok([string]$What) { Say "ok: $What" }
function Changed([string]$What) { Say "changed: $What" }
function Tell-Person([string]$What) { if (-not $script:PersonTasks.Contains($What)) { $script:PersonTasks.Add($What) } }
function Has-Consent([string]$Key) { return $script:YesKeys -contains $Key }

# Copies a file or folder into the dated backup folder, keeping its place under $HOME, once a run.
function Save-Backup([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path) -or $script:Saved.ContainsKey($Path)) { return }
    $full = (Resolve-Path -LiteralPath $Path).Path
    $rel = if ($full.StartsWith($HOME, [StringComparison]::OrdinalIgnoreCase)) { $full.Substring($HOME.Length).TrimStart('\') } else { $full.Replace(':', '') }
    $dest = Join-Path $script:Backup $rel
    # The first copy of the day stays: a later run must not replace the state before the first change.
    if (Test-Path -LiteralPath $dest) { $script:Saved[$Path] = $true; return }
    New-Item -ItemType Directory -Force -Path (Split-Path $dest) | Out-Null
    Copy-Item -LiteralPath $full -Destination $dest -Recurse -Force
    $script:Saved[$Path] = $true
}

# Runs a program and fails on a nonzero exit, with its output in the message.
function Invoke-Checked([string]$Exe, [string[]]$Arguments) {
    $out = & $Exe @Arguments 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) { throw "$Exe $($Arguments -join ' ') exited ${LASTEXITCODE}: $($out.Trim())" }
    return $out
}

function Herdr([string[]]$Arguments) { return Invoke-Checked $script:AppExe $Arguments }

function Read-Json([string]$Path) {
    try { return Get-Content -LiteralPath $Path -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable }
    catch { Stop-Install "$Path is not plain JSON ($($_.Exception.Message))" 'fix the file by hand (comments and trailing commas are not read), then run again' }
}

function Write-Json([string]$Path, $Data) {
    Save-Backup $Path
    New-Item -ItemType Directory -Force -Path (Split-Path $Path) | Out-Null
    $tmp = "$Path.herdr-custom-tmp"
    ($Data | ConvertTo-Json -Depth 100) + "`n" | Set-Content -LiteralPath $tmp -Encoding utf8NoBOM -NoNewline
    Move-Item -LiteralPath $tmp -Destination $Path -Force
}

# With CRLF read as LF, as build.py computes known-files.json: files Herdr cloned here have CRLF.
function Get-Sha256([string]$Path) {
    $bytes = [IO.File]::ReadAllBytes($Path)
    $text = [Text.Encoding]::Latin1.GetString($bytes).Replace("`r`n", "`n")
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::Latin1.GetBytes($text))).ToLowerInvariant()
}

function Get-Known {
    if (-not $script:Known) { $script:Known = Read-Json (Join-Path $script:Bundle 'install\known-files.json') }
    return $script:Known
}

function Test-Link([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    return [bool]($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint))
}

# Copies $Src to $Dest. A link at $Dest is replaced by the file: copying onto it would write into the
# file it points to and leave the link.
function Copy-Over([string]$Src, [string]$Dest) {
    New-Item -ItemType Directory -Force -Path (Split-Path $Dest) | Out-Null
    if (Test-Link $Dest) { Remove-Item -LiteralPath $Dest -Force }
    Copy-Item -LiteralPath $Src -Destination $Dest -Force
}

# Installs a shipped file. An installed copy that is an earlier shipped version of the same file
# (known-files.json, under $Key) is replaced; any other content is someone's edit, and is replaced
# only with consent, after a backup, as is a link. Returns whether it wrote the file.
function Install-File([string]$Src, [string]$Dest, [string]$Key, [string]$Consent) {
    if (Test-Link $Dest) {
        if (-not (Has-Consent $Consent)) { Stop-ForConsent $Consent "$Dest is a link to $((Get-Item -LiteralPath $Dest -Force).Target), not this bundle's file" }
        Save-Backup $Dest
    } elseif (Test-Path -LiteralPath $Dest) {
        if ([IO.File]::ReadAllBytes($Src).Length -eq (Get-Item -LiteralPath $Dest).Length -and (Get-FileHash -LiteralPath $Src).Hash -eq (Get-FileHash -LiteralPath $Dest).Hash) { Ok "$Dest is current"; return $false }
        $known = (Get-Known)[$Key]
        if (@($known) -notcontains (Get-Sha256 $Dest) -and -not (Test-SameClone $Src $Dest) -and -not (Has-Consent $Consent)) {
            Stop-ForConsent $Consent "$Dest differs from every version this bundle shipped: someone edited it. Compare it with $Src and carry the edit over if it is still wanted"
        }
        Save-Backup $Dest
    }
    Copy-Over $Src $Dest
    # A folder that came through a browser carries the Mark of the Web, which the person's
    # RemoteSigned policy refuses for scripts; these are the bundle's own files.
    Unblock-File -LiteralPath $Dest
    Changed "installed $Dest"
    return $true
}

# A mod.json Herdr wrote when an earlier copy cloned a mod: the shipped one apart from the version it
# was cloned from and the formatting.
function Test-SameClone([string]$Src, [string]$Dest) {
    if ([IO.Path]::GetExtension($Src) -ne '.json') { return $false }
    try { $a = Get-Content -LiteralPath $Src -Raw | ConvertFrom-Json -AsHashtable; $b = Get-Content -LiteralPath $Dest -Raw | ConvertFrom-Json -AsHashtable } catch { return $false }
    if ($a -isnot [System.Collections.IDictionary] -or $b -isnot [System.Collections.IDictionary]) { return $false }
    $na = $a['cloned_from']; $nb = $b['cloned_from']
    if ("$($na['name'])" -ne "$($nb['name'])") { return $false }
    foreach ($d in $a, $b) { $d.Remove('cloned_from') }
    return ($a | ConvertTo-Json -Depth 20 -Compress) -eq ($b | ConvertTo-Json -Depth 20 -Compress)
}

# Adds lines to the end of a text file once, identified by the marker comment.
function Add-Block([string]$Path, [string]$Marker, [string[]]$Lines) {
    $text = if (Test-Path -LiteralPath $Path) { Get-Content -LiteralPath $Path -Raw -Encoding utf8 } else { '' }
    if ($null -eq $text) { $text = '' }
    if ($text.Contains($Marker)) { Ok "$Path already has the $Marker lines"; return }
    Save-Backup $Path
    $sep = if (-not $text -or $text.EndsWith("`n`n")) { '' } elseif ($text.EndsWith("`n")) { "`n" } else { "`n`n" }
    New-Item -ItemType Directory -Force -Path (Split-Path $Path) | Out-Null
    $text + $sep + (($Marker, $Lines | ForEach-Object { $_ }) -join "`n") + "`n" | Set-Content -LiteralPath $Path -Encoding utf8 -NoNewline
    Changed "added the $Marker lines to $Path"
}

# The .NET Framework compiler that ships with Windows.
function Invoke-Csc([string[]]$Arguments) {
    $csc = Join-Path $script:Fw 'csc.exe'
    if (-not (Test-Path -LiteralPath $csc)) { throw "the .NET Framework compiler is missing: $csc" }
    Invoke-Checked $csc (@('/nologo') + $Arguments) | Out-Null
}

# Builds an exe from C# when the exe is missing or the source changed since it was built here.
function Build-Once([string]$Source, [string]$Exe, [string[]]$CscArguments) {
    $stamp = Join-Path $script:StateDir ((Split-Path $Exe -Leaf) + '.sha256')
    $digest = Get-Sha256 $Source
    if ((Test-Path -LiteralPath $Exe) -and (Test-Path -LiteralPath $stamp) -and (Get-Content -LiteralPath $stamp -Raw).Trim() -eq $digest) {
        Ok "$Exe is built from this bundle's source"; return
    }
    Save-Backup $Exe
    Push-Location (Split-Path $Source)
    try { Invoke-Csc $CscArguments } finally { Pop-Location }
    New-Item -ItemType Directory -Force -Path $script:StateDir | Out-Null
    Set-Content -LiteralPath $stamp -Value $digest
    Changed "built $Exe"
}

# JSON compared as Herdr reads it: key order, number spelling and cloned_from aside.
function Test-SameJson($A, $B) {
    function Norm($x) {
        if ($x -is [System.Collections.IDictionary]) {
            $o = [ordered]@{}
            foreach ($k in ($x.Keys | Where-Object { $_ -ne 'cloned_from' } | Sort-Object)) { $o[$k] = Norm $x[$k] }
            return $o
        }
        if ($x -is [System.Collections.IList]) { return , @($x | ForEach-Object { Norm $_ }) }
        if ($x -is [double] -or $x -is [decimal] -or $x -is [single]) { return [math]::Round([double]$x, 6) }
        return $x
    }
    return ((Norm $A) | ConvertTo-Json -Depth 100 -Compress) -eq ((Norm $B) | ConvertTo-Json -Depth 100 -Compress)
}
