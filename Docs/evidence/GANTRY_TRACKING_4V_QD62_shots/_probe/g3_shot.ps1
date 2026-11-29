param([string]$OutDir = 'E:\Orca\DATN\Docs\GANTRY_TRACKING_4V_QD62_shots')

. 'E:\Orca\DATN\_scratch\20261125\work\gxlib.ps1'

$frame = 5638846
$shortcutbar = 529510
$navtree = 854982
$afxPane = 9576326

$r1 = Gx-Shot $frame (Join-Path $OutDir '01_gx_gantry_full.png')
"FULL: $r1"
"PANE_SHORTCUT: " + (Gx-Shot $shortcutbar (Join-Path $OutDir '_02a_pane_shortcut.png'))
"PANE_TREE: " + (Gx-Shot $navtree (Join-Path $OutDir '_02b_pane_tree.png'))
"PANE_AFX: " + (Gx-Shot $afxPane (Join-Path $OutDir '_02c_pane_afx.png'))

$full = Join-Path $OutDir '01_gx_gantry_full.png'
$img = [System.Drawing.Image]::FromFile($full)
"FULL_SIZE=" + $img.Width + "x" + $img.Height
$img.Dispose()

function Crop-Save([string]$src, [int]$x, [int]$y, [int]$w, [int]$h, [string]$dst) {
  $im = [System.Drawing.Image]::FromFile($src)
  if ($x + $w -gt $im.Width) { $w = $im.Width - $x }
  if ($y + $h -gt $im.Height) { $h = $im.Height - $y }
  if ($w -lt 1 -or $h -lt 1) { $im.Dispose(); return "CROP_BAD" }
  $bmp = New-Object System.Drawing.Bitmap($w, $h)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.DrawImage($im, (New-Object System.Drawing.Rectangle(0,0,$w,$h)), (New-Object System.Drawing.Rectangle($x,$y,$w,$h)), [System.Drawing.GraphicsUnit]::Pixel)
  $g.Dispose()
  $bmp.Save($dst, [System.Drawing.Imaging.ImageFormat]::Png)
  $bmp.Dispose(); $im.Dispose()
  return "$dst ${w}x${h}"
}

# frame rect is -8,-8,1936x1096 ; left dock pane screen rect 0,75,209x960
$ox = 0 - (-8)
$oy = 75 - (-8)
"CROP_NAV: " + (Crop-Save $full $ox $oy 209 960 (Join-Path $OutDir '02_gx_navtree.png'))
# also crop just the tree control region 1,151,207x748
"CROP_TREE: " + (Crop-Save $full (1+8) (151+8) 207 748 (Join-Path $OutDir '_02d_tree_only.png'))
# crop center editor area (MDI) for context
"CROP_MDI: " + (Crop-Save $full (215+8) (102+8) 1442 931 (Join-Path $OutDir '_02e_mdi_area.png'))
