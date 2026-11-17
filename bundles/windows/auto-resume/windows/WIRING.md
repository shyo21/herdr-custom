# Auto-resume wiring as installed

## Last lines of the PowerShell 7 profile (`Documents\PowerShell\Microsoft.PowerShell_profile.ps1`)

```powershell
$__herdrResumeProfile = Join-Path $(if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $HOME '.claude' }) 'herdr-resume\profile.ps1'
if (Test-Path -LiteralPath $__herdrResumeProfile) { . $__herdrResumeProfile }
Remove-Variable __herdrResumeProfile
```

## `hooks.SessionStart` entry in `~/.claude/settings.json`

```json
{
  "matcher": "*",
  "hooks": [
    {
      "type": "command",
      "command": "pwsh -NoProfile -NonInteractive -File \"<home>/.claude/herdr-resume/herdr-resume.ps1\" mark claude",
      "timeout": 10
    }
  ]
}
```

Files live in `~/.claude/herdr-resume/` (`herdr-resume.ps1`, `profile.ps1`, `herdr-resume.test.ps1`, `data\`).
