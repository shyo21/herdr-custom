# Test helper: pretends to be an agent that works for a few seconds, then
# finishes. Herdr treats a program that reports OSC 7501 status as an agent.
# Usage: hc run --bg --no-parent --no-notify --name notify-test --label herdr.space=<space id> pwsh -NoProfile -File C:\full\path\fake-agent.ps1 [seconds]
param([int]$Seconds = 6)
$esc = [char]27; $bel = [char]7
Write-Host -NoNewline "$esc]7501;state=working:title=notify test$bel"; Write-Host "working"
Start-Sleep -Seconds $Seconds
Write-Host -NoNewline "$esc]7501;state=idle:title=notify test$bel"; Write-Host "finished"
Start-Sleep -Seconds 600
