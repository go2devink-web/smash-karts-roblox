param(
    [int]$X = 960,
    [int]$Y = 880,
    [string]$ProcessName = "RobloxStudioBeta"
)

# Click a screen point inside the focused Studio window (DPI aware).
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class StudioClick {
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int X, int Y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint flags, int dx, int dy, uint data, UIntPtr extra);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    public const uint LEFTDOWN = 0x0002;
    public const uint LEFTUP = 0x0004;
}
"@
[StudioClick]::SetProcessDPIAware() | Out-Null

$proc = Get-Process $ProcessName -ErrorAction SilentlyContinue |
    Where-Object { $_.MainWindowHandle -ne 0 } |
    Select-Object -First 1
if (-not $proc) { Write-Error "Studio is not running." }

if ([StudioClick]::GetForegroundWindow() -ne $proc.MainWindowHandle) {
    (New-Object -ComObject WScript.Shell).AppActivate($proc.Id) | Out-Null
    Start-Sleep -Milliseconds 600
}

[StudioClick]::SetCursorPos($X, $Y) | Out-Null
Start-Sleep -Milliseconds 150
[StudioClick]::mouse_event([StudioClick]::LEFTDOWN, 0, 0, 0, [UIntPtr]::Zero)
[StudioClick]::mouse_event([StudioClick]::LEFTUP, 0, 0, 0, [UIntPtr]::Zero)
Write-Host "clicked $X,$Y"
