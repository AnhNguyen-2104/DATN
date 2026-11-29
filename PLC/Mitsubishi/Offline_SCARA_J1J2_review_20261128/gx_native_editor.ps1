param([switch]$Apply)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes
Add-Type @"
using System;
using System.Text;
using System.Runtime.InteropServices;
public class GXEdit {
 [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr h,uint m,IntPtr w,IntPtr l);
 [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr h,uint m,IntPtr w,StringBuilder l);
 [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr h,uint m,IntPtr w,string l);
 [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h,out uint p);
 [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h,int index);
}
"@
$procs=@(Get-Process GD2 | Where-Object { $_.MainWindowHandle -ne 0 })
if($procs.Count -ne 1){throw 'Unexpected number of visible GX instances'}
$proc=$procs[0]
if($proc.MainWindowTitle -notmatch 'DATN_LINE\\Robot_SCARA.*ABS_Home.*Program.*ST' -or $proc.MainWindowTitle -match 'Monitor|Online Change'){throw 'Unexpected project/window'}
$root=[System.Windows.Automation.AutomationElement]::FromHandle($proc.MainWindowHandle)
$nodes=@($root.FindAll([System.Windows.Automation.TreeScope]::Descendants,[System.Windows.Automation.Condition]::TrueCondition)|Where-Object {$_.Current.ClassName -eq 'RichEdit20W' -and $_.Current.Name.StartsWith('(* ABS_Home') -and -not $_.Current.IsOffscreen})
if($nodes.Count -ne 1){throw 'Editor not unique'}
$h=[IntPtr]$nodes[0].Current.NativeWindowHandle
$owner=[uint32]0
[GXEdit]::GetWindowThreadProcessId($h,[ref]$owner)|Out-Null
if($owner -ne $proc.Id -or ([GXEdit]::GetWindowLong($h,-16) -band 0x800)){throw 'Editor owner/read-only mismatch'}
function ReadEditor {
 $n=[GXEdit]::SendMessage($h,14,[IntPtr]::Zero,[IntPtr]::Zero).ToInt32()
 if($n -lt 10000 -or $n -gt 100000){throw ('Unexpected length '+$n)}
 $sb=New-Object Text.StringBuilder ($n+2)
 [GXEdit]::SendMessage($h,13,[IntPtr]($n+2),$sb)|Out-Null
 $sb.ToString()
}
function Normalize([string]$v){return ($v -replace '\s+','')}
$old=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'ABS_Home.from_GX.st')).Replace('bAckTimerRun := FALSE; bAckTimerRestart := FALSE;','bAckTimerRun := FALSE; bAckTimerRestart := FALSc')
$new=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'ABS_Home.GX_901_diagnostic.st'))
$actual=ReadEditor; [IO.File]::WriteAllText((Join-Path $PSScriptRoot "GX_native_before.st"),$actual)
if((Normalize $actual) -cne (Normalize $old)){throw ('Editor mismatch '+$actual.Length)}
'Verified exact editor content; chars='+$actual.Length
if(-not $Apply){return}
# EM_SETSEL and EM_REPLACESEL directed only to the verified offline source editor.
[GXEdit]::SendMessage($h,177,[IntPtr]0,[IntPtr](-1))|Out-Null
[GXEdit]::SendMessage($h,194,[IntPtr]1,$new)|Out-Null
Start-Sleep -Milliseconds 300
$after=ReadEditor
if((Normalize $after) -cne (Normalize $new)){throw ('Readback mismatch; no Save. chars='+$after.Length)}
[IO.File]::WriteAllText((Join-Path $PSScriptRoot 'GX_901_native_readback.st'),$after)
'Verified replacement readback, not yet saved; chars='+$after.Length
