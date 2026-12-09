param(
    [string]$Out = "studio-shot.png",
    [string]$ProcessName = "RobloxStudioBeta"
)

# Capture a window's pixels even if it is partially covered, using PrintWindow
# with PW_RENDERFULLCONTENT, then fall back to a normal screen capture.
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

Add-Type @"
using System;
using System.Runtime.InteropServices;
public class WinCap2 {
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr hWnd, IntPtr hdcBlt, uint nFlags);
    public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
}
"@

$proc = Get-Process $ProcessName -ErrorAction SilentlyContinue |
    Where-Object { $_.MainWindowHandle -ne 0 } |
    Select-Object -First 1

if (-not $proc) {
    Write-Error "No window found for process '$ProcessName'."
}

# Make this PowerShell process DPI-aware before reading window geometry, or
# Windows reports virtualized (smaller) sizes and PrintWindow crops the window.
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class DpiHelper {
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("shcore.dll")] public static extern int SetProcessDpiAwareness(int value);
}
"@
try { [DpiHelper]::SetProcessDpiAwareness(2) | Out-Null } catch { [DpiHelper]::SetProcessDPIAware() | Out-Null }
Start-Sleep -Milliseconds 200

$handle = $proc.MainWindowHandle
if ([WinCap2]::IsIconic($handle)) {
    [WinCap2]::ShowWindow($handle, 9) | Out-Null # SW_RESTORE
    Start-Sleep -Milliseconds 600
}

$rect = New-Object WinCap2+RECT
[WinCap2]::GetWindowRect($handle, [ref]$rect) | Out-Null
$width = $rect.Right - $rect.Left
$height = $rect.Bottom - $rect.Top
if ($width -le 0 -or $height -le 0) {
    Write-Error "Window has no visible area."
}

$fullOut = [System.IO.Path]::GetFullPath($Out)
$bmp = New-Object System.Drawing.Bitmap $width, $height
$graphics = [System.Drawing.Graphics]::FromImage($bmp)
$captured = $false
try {
    $hdc = $graphics.GetHdc()
    try {
        $captured = [WinCap2]::PrintWindow($handle, $hdc, 2)
    } finally {
        $graphics.ReleaseHdc($hdc)
    }
} catch {
    $captured = $false
}

if (-not $captured) {
    # Fallback: bring to front and copy from screen.
    [WinCap2]::ShowWindow($handle, 3) | Out-Null
    [WinCap2]::SetForegroundWindow($handle) | Out-Null
    Start-Sleep -Milliseconds 800
    $graphics.CopyFromScreen($rect.Left, $rect.Top, 0, 0, $bmp.Size)
}

$bmp.Save($fullOut, [System.Drawing.Imaging.ImageFormat]::Png)
$graphics.Dispose()
$bmp.Dispose()

Write-Host "saved $fullOut ($width x $height, printwindow=$captured)"
