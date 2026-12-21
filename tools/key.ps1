param([string]$KeyList = "NONE", [int]$DelayMs = 250)
$Keys = $KeyList -split ","
Add-Type @"
using System; using System.Runtime.InteropServices;
public class W {
 [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
 [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
 [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
 [DllImport("user32.dll")] public static extern uint MapVirtualKey(uint code, uint type);
 [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
 [DllImport("user32.dll")] public static extern void mouse_event(uint f, int dx, int dy, uint d, UIntPtr e);
}
"@
$p = Get-Process Rivals2-Win64-Shipping -ErrorAction Stop | Select -First 1
$h = $p.MainWindowHandle
# Alt trick to allow foreground switch
# no alt trick
[W]::SetForegroundWindow($h) | Out-Null
Start-Sleep -Milliseconds 400
$map = @{ ENTER=0x0D; ESC=0x1B; UP=0x26; DOWN=0x28; LEFT=0x25; RIGHT=0x27; SPACE=0x20; BACK=0x08; TAB=0x09 }
foreach ($k in $Keys) {
  if ($k -eq "NONE") { continue }
  if ($k -like "CLICK:*") { $parts = $k.Split(":"); [W]::SetCursorPos([int]$parts[1]*2, [int]$parts[2]*2) | Out-Null; Start-Sleep -Milliseconds 150; [W]::mouse_event(2,0,0,0,[UIntPtr]::Zero); Start-Sleep -Milliseconds 60; [W]::mouse_event(4,0,0,0,[UIntPtr]::Zero); Start-Sleep -Milliseconds $DelayMs; continue }
  if ($map.ContainsKey($k)) { $vk = $map[$k] } else { $vk = [byte][char]$k.ToUpper() }
  $sc = [W]::MapVirtualKey($vk, 0)
  $ext = 0; if ($vk -in 0x25,0x26,0x27,0x28) { $ext = 1 }
  [W]::keybd_event($vk, $sc, $ext, [UIntPtr]::Zero); Start-Sleep -Milliseconds 60
  [W]::keybd_event($vk, $sc, ($ext -bor 2), [UIntPtr]::Zero); Start-Sleep -Milliseconds $DelayMs
}
