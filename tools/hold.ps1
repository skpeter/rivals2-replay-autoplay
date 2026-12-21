param([int]$vk, [int]$ms)
Add-Type -Namespace W -Name K -MemberDefinition '[DllImport("user32.dll")] public static extern void keybd_event(byte b, byte s, uint f, UIntPtr e);'
[W.K]::keybd_event([byte]$vk,0,0,[UIntPtr]::Zero); Start-Sleep -Milliseconds $ms; [W.K]::keybd_event([byte]$vk,0,2,[UIntPtr]::Zero)
