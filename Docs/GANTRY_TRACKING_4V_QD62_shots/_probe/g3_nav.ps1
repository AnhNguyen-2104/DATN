param([string]$Out = 'E:\Orca\DATN\Docs\GANTRY_TRACKING_4V_QD62_shots\03_navtree_dump.txt')

. 'E:\Orca\DATN\_scratch\20261125\work\gxlib.ps1'

$h = [IntPtr]854982
$el = [System.Windows.Automation.AutomationElement]::FromHandle($h)
$W = [System.Windows.Automation.TreeWalker]::RawViewWalker
$sb = New-Object System.Text.StringBuilder
$script:n = 0
$script:seen = New-Object 'System.Collections.Generic.HashSet[string]'

function Walk-Elem([object]$e, [int]$d) {
  if ($null -eq $e -or $d -gt 8 -or $script:n -gt 4000) { return }
  $c = $null
  try { $c = $e.Current } catch { return }
  $rid = ''; try { $rid = ($c.GetRuntimeId() -join '.') } catch {}
  if ($rid -ne '' -and -not $script:seen.Add($rid)) { return }
  $script:n++
  $name = ''; try { $name = $c.Name } catch {}
  $name = $name -replace "`r?`n", ' '
  $ct = ''; try { $ct = $c.ControlType.ProgrammaticName } catch {}
  $aid = ''; try { $aid = $c.AutomationId } catch {}
  $cls = ''; try { $cls = $c.ClassName } catch {}
  $en = ''; try { $en = $c.IsEnabled } catch {}
  $off = ''; try { $off = $c.IsOffscreen } catch {}
  [void]$sb.AppendLine(('  ' * $d) + "d$d ct=$ct aid='$aid' class='$cls' en=$en off=$off name='$name'")
  $ch = $null
  try { $ch = $W.GetFirstChild($e) } catch {}
  while ($null -ne $ch) {
    Walk-Elem $ch ($d + 1)
    $nxt = $null
    try { $nxt = $W.GetNextSibling($ch) } catch {}
    $ch = $nxt
  }
}

$rootDesc = ''
try { $rootDesc = "ROOT ct=" + $el.Current.ControlType.ProgrammaticName + " aid='" + $el.Current.AutomationId + "' class='" + $el.Current.ClassName + "' name='" + $el.Current.Name + "'" } catch { $rootDesc = "ROOT_READ_FAIL" }
$rootDesc
Walk-Elem $el 0
$txt = $sb.ToString()
[IO.File]::WriteAllText($Out, $rootDesc + "`r`n" + $txt, (New-Object Text.UTF8Encoding($false)))
"WROTE $Out LINES=" + (($txt -split "`n").Count) + " NODES=" + $script:n
