param([switch]$Apply)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes,System.Windows.Forms
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class GuardGX {
 [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow(); [DllImport("user32.dll")] public static extern bool SetCursorPos(int x,int y); [DllImport("user32.dll")] public static extern void mouse_event(uint f,uint x,uint y,uint d,UIntPtr e);
 [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
 [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
}
"@
$proc=Get-Process GD2
if(@($proc).Count -ne 1 -or $proc.MainWindowTitle -notmatch 'DATN_LINE\\Robot_SCARA.*ABS_Home.*Program.*ST' -or $proc.MainWindowTitle -match 'Monitor|Online Change'){throw 'Unexpected project/window; stopped'}
$h=$proc.MainWindowHandle
$root=[System.Windows.Automation.AutomationElement]::FromHandle($h)
$nodes=@($root.FindAll([System.Windows.Automation.TreeScope]::Descendants,[System.Windows.Automation.Condition]::TrueCondition)|Where-Object {$_.Current.ClassName -eq 'RichEdit20W' -and $_.Current.Name.StartsWith('(* ABS_Home') -and -not $_.Current.IsOffscreen})
if($nodes.Count -ne 1){throw ('Unexpected editor count '+$nodes.Count)}
$ed=$nodes[0]
$w=[uint32]0
[GuardGX]::SetForegroundWindow($h)|Out-Null
(New-Object -ComObject WScript.Shell).AppActivate($proc.Id)|Out-Null
try { $ed.SetFocus() } catch { $r=$ed.Current.BoundingRectangle; if($r.Width -lt 200 -or $r.Height -lt 100){throw}; [GuardGX]::SetCursorPos([int]($r.X+$r.Width/2),[int]($r.Y+$r.Height/2))|Out-Null; [GuardGX]::mouse_event(2,0,0,0,[UIntPtr]::Zero); [GuardGX]::mouse_event(4,0,0,0,[UIntPtr]::Zero) }
Start-Sleep -Milliseconds 350
function CheckFocus {
 $fg=[GuardGX]::GetForegroundWindow()
 $owner=[uint32]0
 [GuardGX]::GetWindowThreadProcessId($fg,[ref]$owner)|Out-Null
 $f=[System.Windows.Automation.AutomationElement]::FocusedElement
 if($owner -ne $proc.Id -or $f.Current.ClassName -ne 'RichEdit20W' -or $f.Current.NativeWindowHandle -ne $ed.Current.NativeWindowHandle){throw 'Editor focus not verified'}
}
function Normalize([string]$v){return ($v -replace '\s+','')}
function CopyEditor {
 CheckFocus
 [System.Windows.Forms.SendKeys]::SendWait('^a')
 [System.Windows.Forms.SendKeys]::SendWait('^c')
 Start-Sleep -Milliseconds 650
 return [System.Windows.Forms.Clipboard]::GetText()
}
$old=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'ABS_Home.from_GX.st'))
$new=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'ABS_Home.GX_901_diagnostic.st'))
$actual=CopyEditor
if((Normalize $actual) -cne (Normalize $old)){throw ('Editor content does not match original; no edit. chars='+$actual.Length)}
'Verified original editor content; chars='+$actual.Length
if(-not $Apply){return}
CheckFocus
[System.Windows.Forms.Clipboard]::SetText($new)
[System.Windows.Forms.SendKeys]::SendWait('^v')
Start-Sleep -Milliseconds 900
$after=CopyEditor
if((Normalize $after) -cne (Normalize $new)){throw ('Paste readback mismatch; NOT saved. chars='+$after.Length)}
[IO.File]::WriteAllText((Join-Path $PSScriptRoot 'GX_901_editor_readback.st'),$after)
CheckFocus
[System.Windows.Forms.SendKeys]::SendWait('^s')
Start-Sleep -Milliseconds 700
'Verified edited editor text; sent local Save only; no compile or PLC write. chars='+$after.Length
