# Windows notification helper the toast-custom mod calls. It uses WinRT, so it runs on Windows PowerShell 5.1 (powershell.exe).
#  toast.ps1 post <tag> <title> <body> [<click uri>]   posts silently; the same tag replaces the earlier notification
#  toast.ps1 remove <tag>...                          removes those notifications from the notification center
# Notifications show under the name (Herdr) registered at HKCU\Software\Classes\AppUserModelId\Herdr.Notify.
param([Parameter(Position = 0)][string]$Command, [Parameter(Position = 1, ValueFromRemainingArguments = $true)][string[]]$Rest = @())
$ErrorActionPreference = 'Stop'
$App = 'Herdr.Notify'
$Group = 'herdr'
try {
    [void][Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
    [void][Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime]
    if (-not (Test-Path "HKCU:\Software\Classes\AppUserModelId\$App")) { throw "알림 앱 이름($App)이 등록돼 있지 않습니다" }
    switch ($Command) {
        'post' {
            if ($Rest.Count -lt 3) { throw '사용법: post <tag> <title> <body> [<click uri>]' }
            $tag, $title, $body, $uri = $Rest
            $esc = { param($s) [Security.SecurityElement]::Escape([string]$s) }
            $launch = if ($uri) { " activationType=`"protocol`" launch=`"$(& $esc $uri)`"" } else { '' }
            $xml = [Windows.Data.Xml.Dom.XmlDocument]::new()
            $xml.LoadXml("<toast$launch><visual><binding template=`"ToastGeneric`"><text>$(& $esc $title)</text><text>$(& $esc $body)</text></binding></visual><audio silent=`"true`"/></toast>")
            $n = [Windows.UI.Notifications.ToastNotification]::new($xml)
            $n.Tag = $tag
            $n.Group = $Group
            [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($App).Show($n)
        }
        'remove' {
            foreach ($tag in $Rest) { [Windows.UI.Notifications.ToastNotificationManager]::History.Remove($tag, $Group, $App) }
        }
        default { throw "알 수 없는 사용법입니다: $Command" }
    }
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 1
}
