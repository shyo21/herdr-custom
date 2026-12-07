# For Windows to open herdr-toast: when a notification is clicked, a Start menu shortcut carrying the notification's app id (Herdr.Notify) must exist.
# This makes or fixes that shortcut ("Herdr Notifier") and deletes the one copies before 2026-12-07 made ("Herdr 알림").
# Its target is the Herdr app, so opening it only opens Herdr.
#   pwsh -NoProfile -File install-shortcut.ps1 [-Remove]
param([switch]$Remove)
$ErrorActionPreference = 'Stop'
$programs = [Environment]::GetFolderPath('Programs')
$lnk = Join-Path $programs 'Herdr Notifier.lnk'
$old = Join-Path $programs 'Herdr 알림.lnk'
if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old }
if ($Remove) { if (Test-Path -LiteralPath $lnk) { Remove-Item -LiteralPath $lnk }; return }
$exe = Join-Path $env:LOCALAPPDATA 'Programs\herdr-app\herdr-app.exe'
$s = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
$s.TargetPath = $exe
$s.WorkingDirectory = $env:USERPROFILE
$s.Description = 'Herdr 알림이 쓰는 바로가기'
$s.Save()
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class HerdrAumid {
    [StructLayout(LayoutKind.Sequential, Pack = 4)] public struct PropertyKey { public Guid fmtid; public uint pid; }
    [StructLayout(LayoutKind.Explicit, Size = 16)] public struct PropVariant { [FieldOffset(0)] public ushort vt; [FieldOffset(8)] public IntPtr p; }
    [ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99")]
    interface IPropertyStore {
        void GetCount(out uint c); void GetAt(uint i, out PropertyKey k); void GetValue(ref PropertyKey k, out PropVariant v);
        void SetValue(ref PropertyKey k, ref PropVariant v); void Commit();
    }
    [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = false)]
    static extern void SHGetPropertyStoreFromParsingName(string path, IntPtr bc, int flags, ref Guid riid, [MarshalAs(UnmanagedType.Interface)] out IPropertyStore ps);
    public static void Set(string path, string id) {
        Guid iid = typeof(IPropertyStore).GUID;
        IPropertyStore ps;
        SHGetPropertyStoreFromParsingName(path, IntPtr.Zero, 2 /* GPS_READWRITE */, ref iid, out ps);
        PropertyKey key = new PropertyKey { fmtid = new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3"), pid = 5 };  // System.AppUserModel.ID
        PropVariant v = new PropVariant { vt = 31 /* VT_LPWSTR */, p = Marshal.StringToCoTaskMemUni(id) };
        try { ps.SetValue(ref key, ref v); ps.Commit(); } finally { Marshal.FreeCoTaskMem(v.p); Marshal.ReleaseComObject(ps); }
    }
}
'@
[HerdrAumid]::Set($lnk, 'Herdr.Notify')
"바로가기: $lnk"
