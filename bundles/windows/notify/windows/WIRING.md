# Notification wiring as installed

Mod folder: `<app home>\mods\toast-custom\` (`main.js`, `mod.json`, `toast.ps1`, `herdr-toast.cs`, `herdr-toast.exe` built from the .cs, `herdr.png` icon, `install-shortcut.ps1`). The exe and the png are left out of this zip.

Layout `<app home>\layouts\Herdr-Custom.json` (a clone of `main`):

- root object: `"toast": "toast-custom"`
- appended to the children of the column `"id": "work"`:
  `{"id": "notify-watch", "type": "block", "size": {"px": 0}, "content": {"mod": "toast-custom", "props": {"watch": true}}}`
- block `"id": "tabs"`: `"content": {"mod": "tabs-custom"}`

Registry, all under HKCU (no elevation):

| Key | Value |
|---|---|
| `Software\Classes\AppUserModelId\Herdr.Notify` | `DisplayName` = `Herdr`, `IconUri` = `<app home>\mods\toast-custom\herdr.png` |
| `Software\Classes\herdr-toast` | default = `URL:Herdr notification`, `URL Protocol` = empty |
| `Software\Classes\herdr-toast\shell\open\command` | default = `"<app home>\mods\toast-custom\herdr-toast.exe" "%1"` |

Start menu shortcut `Herdr 알림.lnk` (target: the Herdr app exe) carrying `System.AppUserModel.ID = Herdr.Notify`, made by `install-shortcut.ps1`.

Build of the click handler: `csc.exe /nologo /target:winexe /out:herdr-toast.exe herdr-toast.cs` with the .NET Framework compiler that ships with Windows.
