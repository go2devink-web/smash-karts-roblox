param(
    [ValidateSet("W", "A", "S", "D", "Space")]
    [string]$Key = "W",
    [int]$HoldMs = 2500
)

# Send a real key-down/key-up pair to the focused Roblox Studio playtest.
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class StudioKeys {
    [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    public const uint KEYUP = 0x0002;
}
"@

Add-Type -AssemblyName System.Windows.Forms
$proc = Get-Process RobloxStudioBeta -ErrorAction SilentlyContinue |
    Where-Object { $_.MainWindowHandle -ne 0 } |
    Select-Object -First 1
if (-not $proc) { Write-Error "Roblox Studio is not running." }

if ([StudioKeys]::GetForegroundWindow() -ne $proc.MainWindowHandle) {
    $wsh = New-Object -ComObject WScript.Shell
    $wsh.AppActivate($proc.Id) | Out-Null
    Start-Sleep -Milliseconds 700
}

$virtualKeys = @{ W = 0x57; A = 0x41; S = 0x53; D = 0x44; Space = 0x20 }
$vk = [byte]$virtualKeys[$Key]
[StudioKeys]::keybd_event($vk, 0, 0, [UIntPtr]::Zero)
Start-Sleep -Milliseconds $HoldMs
[StudioKeys]::keybd_event($vk, 0, [StudioKeys]::KEYUP, [UIntPtr]::Zero)
Write-Host "sent $Key for $HoldMs ms"
