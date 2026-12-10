# herdr-group: list and change the session groups in Herdr's sidebar.
#   pwsh -NoProfile -File herdr-group.ps1 <command> ...   (commands as in $usage below)
# The sidebar (the sheet-side-custom mod) does the change and answers with the space as it now
# is, printed as JSON; a refusal exits 1 with its reason.
$ErrorActionPreference = 'Stop'
$usage = @'
herdr-group list [--all]
herdr-group new NAME [TERMINAL ...] [--color COLOR]
herdr-group move GROUP TERMINAL [TERMINAL ...]
herdr-group remove TERMINAL [TERMINAL ...]
herdr-group rename NAME NEW_NAME
herdr-group color NAME COLOR
herdr-group ungroup NAME
A COLOR is ansi6, ansi3, ansi4, ansi5, ansi2 or ansi1 (the space colors) or a hex value.
--space SPACE takes a space's id or name; without it, the space of the terminals given, else of
this terminal ($env:HC_TERMINAL_ID). --timeout SECONDS: how long to wait for the sidebar (10).
'@
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
function Stop-Group([string]$Message) { [Console]::Error.WriteLine("herdr-group: $Message"); exit 1 }

$words = [Collections.Generic.List[string]]::new()
$space = $null; $timeout = 10.0; $all = $false; $color = $null
for ($i = 0; $i -lt $args.Count; $i++) {
    $a = [string]$args[$i]
    if ($a -in '--space', '--timeout', '--color') {
        if ($i + 1 -ge $args.Count) { Stop-Group "$a needs a value" }
        $v = [string]$args[++$i]
        if ($a -eq '--space') { $space = $v } elseif ($a -eq '--color') { $color = $v } else { $timeout = [double]$v }
    } elseif ($a -eq '--all') { $all = $true }
    elseif ($a -in '-h', '--help') { $usage; exit 0 }
    else { $words.Add($a) }
}
if ($words.Count -eq 0) { Stop-Group "give a command:`n$usage" }
$op = $words[0]
$rest = @($words | Select-Object -Skip 1)
$req = [ordered]@{ op = $op }
switch ($op) {
    'list' { if ($rest.Count) { Stop-Group 'list takes no names' }; if ($all) { $req.all = $true } }
    'new' { if ($rest.Count -lt 1) { Stop-Group 'usage: new NAME [TERMINAL ...] [--color COLOR]' }
        $req.name = $rest[0]; $req.terminals = @($rest | Select-Object -Skip 1); if ($null -ne $color) { $req.color = $color } }
    'move' { if ($rest.Count -lt 2) { Stop-Group 'usage: move GROUP TERMINAL [TERMINAL ...]' }
        $req.group = $rest[0]; $req.terminals = @($rest | Select-Object -Skip 1) }
    'remove' { if ($rest.Count -lt 1) { Stop-Group 'usage: remove TERMINAL [TERMINAL ...]' }; $req.terminals = @($rest) }
    'rename' { if ($rest.Count -ne 2) { Stop-Group 'usage: rename NAME NEW_NAME' }; $req.name = $rest[0]; $req.to = $rest[1] }
    'color' { if ($rest.Count -ne 2) { Stop-Group 'usage: color NAME COLOR' }; $req.name = $rest[0]; $req.color = $rest[1] }
    'ungroup' { if ($rest.Count -ne 1) { Stop-Group 'usage: ungroup NAME' }; $req.name = $rest[0] }
    default { Stop-Group "unknown command '$op':`n$usage" }
}
if ($null -ne $space) { $req.space = $space }
$req.caller = $env:HC_TERMINAL_ID
$id = "$([guid]::NewGuid().ToString('N')).json"
$req.id = $id

$appHome = if ($env:HERDR_APP_HOME) { $env:HERDR_APP_HOME } else { Join-Path $HOME '.config\herdr-app' }
$inbox = Join-Path $appHome 'groups\requests'
$outbox = Join-Path $appHome 'groups\results'
New-Item -ItemType Directory -Force -Path $inbox, $outbox | Out-Null
$request = Join-Path $inbox $id
$answer = Join-Path $outbox $id
# Written whole, then renamed in, so the sidebar never reads half a request.
$tmp = Join-Path $inbox ".$id.tmp"
[IO.File]::WriteAllText($tmp, ($req | ConvertTo-Json -Compress -Depth 5), [Text.UTF8Encoding]::new($false))
Move-Item -LiteralPath $tmp -Destination $request

$deadline = [DateTime]::UtcNow.AddSeconds($timeout)
$unread = $null
$result = $null
while ($null -eq $result) {
    if (Test-Path -LiteralPath $answer) {
        try { $result = [IO.File]::ReadAllText($answer, [Text.Encoding]::UTF8) | ConvertFrom-Json }
        catch { $unread = $_.Exception.Message }  # caught mid-write: read again
    }
    if ($null -ne $result) { break }
    if ([DateTime]::UtcNow -ge $deadline) {
        Remove-Item -LiteralPath $request, $answer -ErrorAction SilentlyContinue
        if ($unread) { Stop-Group "the sidebar's answer $answer is not JSON: $unread" }
        Stop-Group "no answer from Herdr's sidebar in $timeout s. It answers while Herdr is open with the Herdr-Custom layout and its sidebar shown (the sheet-side-custom mod)."
    }
    Start-Sleep -Milliseconds 50
}
Remove-Item -LiteralPath $request, $answer -ErrorAction SilentlyContinue
if (-not $result.ok) { Stop-Group $result.error }
$result.PSObject.Properties.Remove('ok')
$result | ConvertTo-Json -Depth 10
