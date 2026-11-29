param([int]$ProcId = 43688)
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class BW {
  [DllImport("kernel32.dll")] public static extern bool IsWow64Process(IntPtr h, out bool w);
  [DllImport("kernel32.dll")] public static extern IntPtr OpenProcess(uint a, bool i, uint pid);
  [DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr h);
}
"@
$h = [BW]::OpenProcess(0x1000, $false, [uint32]$ProcId)
$w = $false
if ($h -ne [IntPtr]::Zero) { [void][BW]::IsWow64Process($h, [ref]$w); [void][BW]::CloseHandle($h) }
"PROC=$ProcId WOW64(32bit_on_64os)=$w"
"MY_IS64=" + [Environment]::Is64BitProcess
"MY_OS64=" + [Environment]::Is64BitOperatingSystem
