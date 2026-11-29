param([string]$Dir = 'E:\Orca\DATN\_scratch\20261125\work\shots')

Add-Type -AssemblyName System.Drawing

function ImgDiff([string]$a, [string]$b) {
  $ia = [System.Drawing.Bitmap]::FromFile($a)
  $ib = [System.Drawing.Bitmap]::FromFile($b)
  $w = [Math]::Min($ia.Width, $ib.Width)
  $h = [Math]::Min($ia.Height, $ib.Height)
  $fmt = [System.Drawing.Imaging.PixelFormat]::Format32bppArgb
  $ba = New-Object System.Drawing.Bitmap($ia.Width, $ia.Height, $fmt)
  $ga = [System.Drawing.Graphics]::FromImage($ba); $ga.DrawImage($ia, 0, 0); $ga.Dispose()
  $bb = New-Object System.Drawing.Bitmap($ib.Width, $ib.Height, $fmt)
  $gb = [System.Drawing.Graphics]::FromImage($bb); $gb.DrawImage($ib, 0, 0); $gb.Dispose()
  $ia.Dispose(); $ib.Dispose()
  $rect = New-Object System.Drawing.Rectangle(0,0,$w,$h)
  $da = $ba.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, $fmt)
  $db = $bb.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, $fmt)
  $stride = $da.Stride
  $ra = New-Object byte[] ($stride * $h)
  $rb = New-Object byte[] ($stride * $h)
  [System.Runtime.InteropServices.Marshal]::Copy($da.Scan0, $ra, 0, $ra.Length)
  [System.Runtime.InteropServices.Marshal]::Copy($db.Scan0, $rb, 0, $rb.Length)
  $ba.UnlockBits($da); $bb.UnlockBits($db); $ba.Dispose(); $bb.Dispose()
  $tot = 0; $diff = 0
  $minX = $w; $minY = $h; $maxX = -1; $maxY = -1
  for ($y = 0; $y -lt $h; $y++) {
    $off = $y * $stride
    for ($x = 0; $x -lt $w; $x++) {
      $i = $off + $x * 4
      $tot++
      if ([Math]::Abs([int]$ra[$i] - [int]$rb[$i]) -gt 8 -or
          [Math]::Abs([int]$ra[$i+1] - [int]$rb[$i+1]) -gt 8 -or
          [Math]::Abs([int]$ra[$i+2] - [int]$rb[$i+2]) -gt 8) {
        $diff++
        if ($x -lt $minX) { $minX = $x }; if ($x -gt $maxX) { $maxX = $x }
        if ($y -lt $minY) { $minY = $y }; if ($y -gt $maxY) { $maxY = $y }
      }
    }
  }
  $pct = if ($tot -gt 0) { [Math]::Round(100.0 * $diff / $tot, 3) } else { 0 }
  $box = if ($diff -gt 0) { "diffBox=${minX},${minY}..${maxX},${maxY}" } else { "NO-DIFF (pixel-identical)" }
  return "$([IO.Path]::GetFileName($a)) vs $([IO.Path]::GetFileName($b)) : ${w}x${h} diff=$diff/$tot (${pct}%) $box"
}

"### lbl_page series (ps_pages.ps1; WM_VSCROLL SB_TOP + SB_PAGEDOWN; 02:02)"
foreach ($n in 1..5) { ImgDiff (Join-Path $Dir 'lbl_page0.png') (Join-Path $Dir ("lbl_page{0}.png" -f $n)) }
""
"### lbl_p series (ps_pages2.ps1; 300x SB_PAGEUP + SB_PAGEDOWN; 02:03)"
foreach ($n in 1..3) { ImgDiff (Join-Path $Dir 'lbl_p0.png') (Join-Path $Dir ("lbl_p{0}.png" -f $n)) }
""
"### kbd_test vs lbl_p3 (VK_LEFT WM_KEYDOWN at 02:06)"
ImgDiff (Join-Path $Dir 'lbl_p3.png') (Join-Path $Dir 'kbd_test.png')
""
"### gx_03 vs gx_04 vs gx_05 (edit-menu / ctrl+A probes)"
ImgDiff (Join-Path $Dir 'gx_03_after_ctrla.png') (Join-Path $Dir 'gx_04_after_editmenu.png')
ImgDiff (Join-Path $Dir 'gx_04_after_editmenu.png') (Join-Path $Dir 'gx_05_now.png')
""
"### gx_02 vs gx_06 (baseline app-change over 10 min)"
ImgDiff (Join-Path $Dir 'gx_02_local_label.png') (Join-Path $Dir 'gx_06_editmenu.png')
