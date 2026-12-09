param(
    [switch]$NoPlay
)

# Focus the running Roblox Studio window using real mouse input (Windows blocks
# background SetForegroundWindow), then press F5 to start a playtest.
Add-Type -AssemblyName System.Windows.Forms

Add-Type @"
using System;
using System.Runtime.InteropServices;
public class StudioFocus {
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int X, int Y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint flags, int dx, int dy, uint data, UIntPtr extra);
    [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT point);
    public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
    public struct POINT { public int X; public int Y; }
    public const uint LEFTDOWN = 0x0002;
    public const uint LEFTUP = 0x0004;
}
"@

$proc = Get-Process RobloxStudioBeta -ErrorAction SilentlyContinue |
    Where-Object { $_.MainWindowHandle -ne 0 } |
    Select-Object -First 1
if (-not $proc) {
    Write-Error "Roblox Studio is not running."
}

$handle = $proc.MainWindowHandle
$rect = New-Object StudioFocus+RECT
[StudioFocus]::GetWindowRect($handle, [ref]$rect) | Out-Null

$old = New-Object StudioFocus+POINT
[StudioFocus]::GetCursorPos([ref]$old) | Out-Null

# Click the window title bar (never a toolbar button) to legally claim focus.
$clickX = $rect.Left + [int](($rect.Right - $rect.Left) / 2)
$clickY = $rect.Top + 12
[StudioFocus]::SetCursorPos($clickX, $clickY) | Out-Null
Start-Sleep -Milliseconds 150
[StudioFocus]::mouse_event([StudioFocus]::LEFTDOWN, 0, 0, 0, [UIntPtr]::Zero)
[StudioFocus]::mouse_event([StudioFocus]::LEFTUP, 0, 0, 0, [UIntPtr]::Zero)
Start-Sleep -Milliseconds 350
[StudioFocus]::SetForegroundWindow($handle) | Out-Null
Start-Sleep -Milliseconds 350

$foreground = [StudioFocus]::GetForegroundWindow()
$wsh = New-Object -ComObject WScript.Shell

# Windows can refuse focus to a background process; retry click + AppActivate.
for ($attempt = 1; $attempt -le 6 -and $foreground -ne $handle; $attempt++) {
    $wsh.AppActivate($proc.Id) | Out-Null
    Start-Sleep -Milliseconds 250
    [StudioFocus]::SetCursorPos($clickX, $clickY) | Out-Null
    [StudioFocus]::mouse_event([StudioFocus]::LEFTDOWN, 0, 0, 0, [UIntPtr]::Zero)
    [StudioFocus]::mouse_event([StudioFocus]::LEFTUP, 0, 0, 0, [UIntPtr]::Zero)
    Start-Sleep -Milliseconds 500
    [StudioFocus]::SetForegroundWindow($handle) | Out-Null
    Start-Sleep -Milliseconds 500
    $foreground = [StudioFocus]::GetForegroundWindow()
}

Write-Host ("studio hwnd={0} foreground={1} focused={2}" -f $handle, $foreground, ($foreground -eq $handle))

if ($NoPlay) {
    [StudioFocus]::SetCursorPos($old.X, $old.Y) | Out-Null
    exit 0
}
$wsh.SendKeys("{F5}")
Start-Sleep -Milliseconds 600
[StudioFocus]::SetCursorPos($old.X, $old.Y) | Out-Null
Write-Host "sent F5"
