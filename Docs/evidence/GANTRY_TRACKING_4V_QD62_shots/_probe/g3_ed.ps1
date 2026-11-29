param([long]$Hwnd = 56104900, [string]$Out = 'E:\Orca\DATN\Docs\GANTRY_TRACKING_4V_QD62_shots\06_tracking_editor_readback.txt')

. 'E:\Orca\DATN\_scratch\20261125\work\gxlib.ps1'

Add-Type @"
using System;
using System.Text;
using System.Runtime.InteropServices;
public class G3E {
  [DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern IntPtr SendMessageW(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern IntPtr SendMessageW(IntPtr h, uint m, IntPtr w, StringBuilder l);
  public const uint WM_GETTEXTLENGTH = 0x000E;
  public const uint WM_GETTEXT = 0x000D;
  public static int Len(IntPtr h){ return (int)SendMessageW(h,WM_GETTEXTLENGTH,IntPtr.Zero,IntPtr.Zero); }
  public static string Get(IntPtr h, int len){
    var sb=new StringBuilder(len+2);
    SendMessageW(h,WM_GETTEXT,(IntPtr)(len+1),sb);
    return sb.ToString();
  }
}
"@

$h = [IntPtr]$Hwnd
$src = ''
$txt = $null

# 1) UIA TextPattern (read-only)
try {
  $el = [System.Windows.Automation.AutomationElement]::FromHandle($h)
  try {
    $p = $el.GetCurrentPattern([System.Windows.Automation.TextPattern]::Pattern)
    $txt = $p.DocumentRange.GetText(-1)
    if ($null -ne $txt) { $src = 'UIA_TextPattern' }
  } catch { "TEXTPATTERN_FAIL: " + $_.Exception.Message }
  if ($null -eq $txt) {
    try {
      $v = $el.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
      $txt = $v.Current.Value
      if ($null -ne $txt) { $src = 'UIA_ValuePattern' }
    } catch { "VALUEPATTERN_FAIL: " + $_.Exception.Message }
  }
} catch { "UIA_FROMHANDLE_FAIL: " + $_.Exception.Message }

# 2) WM_GETTEXT fallback (read-only, system-marshalled)
$wmL = 0; $wmTxt = $null
try {
  $wmL = [G3E]::Len($h)
  if ($wmL -gt 0 -and $wmL -lt 4000000) { $wmTxt = [G3E]::Get($h, $wmL) }
} catch { "WM_GETTEXT_FAIL: " + $_.Exception.Message }

$cmp1 = if ($null -eq $wmTxt) { 'n/a' } else { $(if ($null -ne $txt -and $txt -eq $wmTxt) { 'EQUAL' } else { 'DIFF' }) }
"UIA_SRC=$src UIA_LEN=" + $(if ($null -eq $txt) { 'null' } else { $txt.Length })
"WM_GETTEXTLENGTH=$wmL WM_LEN=" + $(if ($null -eq $wmTxt) { 'null' } else { $wmTxt.Length }) + " COMPARE=$cmp1"

$chosen = $txt
$chosenSrc = $src
if ($null -eq $chosen -or ($null -ne $wmTxt -and $wmTxt.Length -gt $chosen.Length)) {
  $chosen = $wmTxt; $chosenSrc = 'WM_GETTEXT'
}
if ($null -eq $chosen) { "NO_TEXT_RETRIEVED"; exit 1 }

$header = "SOURCE=$chosenSrc`r`nHANDLE=$Hwnd`r`nCHARS=" + $chosen.Length + "`r`nLINES=" + (($chosen -split "`r?`n").Count) + "`r`n=======BEGIN=======`r`n"
[IO.File]::WriteAllText($Out, $header + $chosen, (New-Object Text.UTF8Encoding($false)))
"WROTE $Out SOURCE=$chosenSrc CHARS=" + $chosen.Length
"---FIRST_15_LINES---"
($chosen -split "`r?`n") | Select-Object -First 15
