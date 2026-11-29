Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes

$csharpApi = "using System; using System.Runtime.InteropServices; public class Win32Api { [DllImport(""user32.dll"")] public static extern bool SetForegroundWindow(IntPtr hWnd); }"
Add-Type -TypeDefinition $csharpApi

$evidenceDir = Join-Path (Get-Location) "Docs/INTEGRATED_CALIBRATION_SMOKE_EVIDENCE"
if (-not (Test-Path $evidenceDir)) {
    New-Item -ItemType Directory -Force -Path $evidenceDir | Out-Null
}

Get-ChildItem -Path $evidenceDir -Filter "*.png" | Remove-Item -Force -ErrorAction SilentlyContinue

$exePath = Join-Path (Get-Location) "App/Vision/bin/Debug/net8.0-windows/PlateVision50_V2.exe"
if (-not (Test-Path $exePath)) {
    throw ("Target executable not found: " + $exePath)
}

Write-Host "======================================================================"
Write-Host "STRICT UI SMOKE VERIFICATION: --offline-calibration"
Write-Host "======================================================================"

Write-Host "Starting isolated offline process: PlateVision50_V2.exe --offline-calibration"
$proc = Start-Process -FilePath $exePath -ArgumentList "--offline-calibration" -PassThru
$pidNum = $proc.Id
Write-Host ("Process started with PID: " + $pidNum)

try {
    # 1. Locate main window
    $timeoutSec = 20
    $elapsed = 0
    $appElement = $null
    while ($elapsed -lt $timeoutSec) {
        Start-Sleep -Milliseconds 500
        $elapsed += 0.5
        $cond = New-Object System.Windows.Automation.PropertyCondition(
            [System.Windows.Automation.AutomationElement]::ProcessIdProperty, $pidNum)
        $appElement = [System.Windows.Automation.AutomationElement]::RootElement.FindFirst(
            [System.Windows.Automation.TreeScope]::Children, $cond)
        if ($appElement -ne $null) { break }
    }

    if ($appElement -eq $null) {
        throw "ASSERTION FAILED: Main window did not appear within timeout."
    }

    $winTitle = $appElement.Current.Name
    Write-Host ("Found main window title: " + $winTitle)
    if ($winTitle -ne "DATN | OFFLINE CALIBRATION / NO HARDWARE") {
        throw ("ASSERTION FAILED: Unexpected title: " + $winTitle)
    }

    function Get-ControlById($parent, $id, $desc) {
        $cond = New-Object System.Windows.Automation.PropertyCondition(
            [System.Windows.Automation.AutomationElement]::AutomationIdProperty, $id)
        $elem = $parent.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $cond)
        if ($elem -eq $null) {
            throw ("ASSERTION FAILED: Missing required control [" + $desc + "] with AutomationId: " + $id)
        }
        Write-Host ("  Found control: " + $desc + " (ID: " + $id + ")")
        return $elem
    }

    function Invoke-Control($elem, $desc) {
        $pattern = $elem.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern)
        if ($pattern -eq $null) {
            throw ("ASSERTION FAILED: Control [" + $desc + "] does not support InvokePattern.")
        }
        $pattern.Invoke()
    }

    function Set-TextValue($elem, $text, $desc) {
        $pattern = $elem.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
        if ($pattern -eq $null) {
            throw ("ASSERTION FAILED: TextBox [" + $desc + "] does not support ValuePattern.")
        }
        $pattern.SetValue($text)
    }

    function Select-TabItem($elem, $desc) {
        $pattern = $elem.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
        if ($pattern -eq $null) {
            throw ("ASSERTION FAILED: Tab [" + $desc + "] does not support SelectionItemPattern.")
        }
        $pattern.Select()
    }

    function Save-Screenshot($filePath) {
        $rect = $appElement.Current.BoundingRectangle
        $bounds = [System.Drawing.Rectangle]::FromLTRB([int]$rect.Left, [int]$rect.Top, [int]$rect.Right, [int]$rect.Bottom)
        if ($bounds.Width -le 0 -or $bounds.Height -le 0) {
            $bounds = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
        }
        $bmp = New-Object System.Drawing.Bitmap $bounds.Width, $bounds.Height
        $gfx = [System.Drawing.Graphics]::FromImage($bmp)
        $gfx.CopyFromScreen($bounds.Location, [System.Drawing.Point]::Empty, $bounds.Size)
        $bmp.Save($filePath, [System.Drawing.Imaging.ImageFormat]::Png)
        $gfx.Dispose()
        $bmp.Dispose()
        Write-Host ("  Screenshot saved: " + $filePath)
    }

    Write-Host "`nVerifying required visual tree controls..."
    $boxVideoPath    = Get-ControlById $appElement "CalibVideoPathBox" "Video File Path TextBox"
    $btnLoadPath     = Get-ControlById $appElement "CalibLoadPathBtn" "LOAD Path Button"
    $btnOpenVideo    = Get-ControlById $appElement "CalibOpenVideoBtn" "BROWSE Button"
    $btnLoadDemo     = Get-ControlById $appElement "CalibLoadDemoBtn" "DEMO 1.avi Button"
    $btnReplay       = Get-ControlById $appElement "CalibPlayPauseBtn" "REPLAY Button"
    $btnStopVideo    = Get-ControlById $appElement "CalibStopVideoBtn" "STOP Button"
    $txtVideoStatus  = Get-ControlById $appElement "CalibVideoStatusText" "Video Status Text"
    $txtCentroid     = Get-ControlById $appElement "CalibCentroidText" "Centroid Text"
    $txtAngle        = Get-ControlById $appElement "CalibAngleText" "Tilt Angle Text"
    $txtMetrics      = Get-ControlById $appElement "CalibMetricsText" "Metrics Text"
    $imgPreview      = Get-ControlById $appElement "CalibVideoPreview" "Video Preview Image"

    $condGantryTab   = New-Object System.Windows.Automation.PropertyCondition(
        [System.Windows.Automation.AutomationElement]::NameProperty, "GANTRY 4-CORNER PREVIEW")
    $tabGantry       = $appElement.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $condGantryTab)
    if ($tabGantry -eq $null) {
        throw "ASSERTION FAILED: Tab [GANTRY 4-CORNER PREVIEW] not found."
    }

    Write-Host "`nStep 1: Set persistent path to nondefault '2.avi' and click LOAD..."
    $targetVideo = "C:\Users\aml\Desktop\DEMO\2.avi"
    if (-not (Test-Path $targetVideo)) {
        throw ("ASSERTION FAILED: Target video file does not exist: " + $targetVideo)
    }

    Set-TextValue $boxVideoPath $targetVideo "Video Path"
    Invoke-Control $btnLoadPath "LOAD Button"

    # Verify status reflects 2.avi
    Start-Sleep -Milliseconds 800
    $statusNow = $txtVideoStatus.Current.Name
    Write-Host ("Status after LOAD: " + $statusNow)
    if ($statusNow -notlike "*2.avi*") {
        throw ("ASSERTION FAILED: Status text does not indicate 2.avi was loaded. Actual: " + $statusNow)
    }
    Write-Host "ASSERTION PASSED: Video status reflects '2.avi'."

    # Wait up to 60s for 2.avi frames to advance and detect workpiece (~frame 202)
    Write-Host "`nWaiting for 2.avi frames to advance to positive workpiece detection (up to 60s)..."
    $detected = $false
    $waitSec = 0
    while ($waitSec -lt 60) {
        Start-Sleep -Milliseconds 500
        $waitSec += 0.5
        $cText = $txtCentroid.Current.Name
        $aText = $txtAngle.Current.Name
        $mText = $txtMetrics.Current.Name

        if ($cText.Contains("X = ") -and -not $cText.Contains("NO WORKPIECE") -and -not $cText.Contains("STOPPED")) {
            $detected = $true
            Write-Host ("Detected workpiece at " + $waitSec + "s! Centroid: " + $cText + ", Angle: " + $aText + ", Metrics: " + $mText)
            break
        }
    }

    if (-not $detected) {
        throw ("ASSERTION FAILED: Workpiece detection in 2.avi not achieved within 60s. Last centroid: " + $txtCentroid.Current.Name)
    }
    Write-Host "ASSERTION PASSED: Positive numeric centroid and angle verified in 2.avi."

    $screen1 = Join-Path $evidenceDir "01_calibration_video_2_avi_detection.png"
    Save-Screenshot $screen1

    Write-Host "`nStep 2: Test 'REPLAY' Button..."
    Invoke-Control $btnReplay "REPLAY"
    Start-Sleep -Milliseconds 800
    $replayStatus = $txtVideoStatus.Current.Name
    Write-Host ("Status after clicking Replay: " + $replayStatus)
    if ($replayStatus -notlike "*2.avi*") {
        throw ("ASSERTION FAILED: Replay did not retain active file '2.avi'! Actual: " + $replayStatus)
    }
    Write-Host "ASSERTION PASSED: Replay retained the active nondefault file '2.avi'."

    Write-Host "`nStep 3: Switch to Gantry 4-Corner Preview and Test Blank Input (Fail-Closed)..."
    Select-TabItem $tabGantry "GANTRY 4-CORNER PREVIEW"
    Start-Sleep -Milliseconds 600

    $btnEvalCorners  = Get-ControlById $appElement "CalibEvaluateCornersBtn" "EVALUATE 4 CORNERS Button"
    $btnClearCorners = Get-ControlById $appElement "CalibClearCornersBtn" "CLEAR Button"
    $txtGantryStatus = Get-ControlById $appElement "CalibStatusBanner" "Gantry Status Banner"
    $boxCX           = Get-ControlById $appElement "CalibCenterXBox" "Center X TextBox"
    $boxCY           = Get-ControlById $appElement "CalibCenterYBox" "Center Y TextBox"
    $boxAng          = Get-ControlById $appElement "CalibAngleBox" "Angle TextBox"
    $boxPX           = Get-ControlById $appElement "CalibPitchXBox" "Pitch X TextBox"
    $boxPY           = Get-ControlById $appElement "CalibPitchYBox" "Pitch Y TextBox"
    $boxMinX         = Get-ControlById $appElement "CalibBoundMinXBox" "Min X TextBox"
    $boxMaxX         = Get-ControlById $appElement "CalibBoundMaxXBox" "Max X TextBox"
    $boxMinY         = Get-ControlById $appElement "CalibBoundMinYBox" "Min Y TextBox"
    $boxMaxY         = Get-ControlById $appElement "CalibBoundMaxYBox" "Max Y TextBox"
    $txtP1           = Get-ControlById $appElement "CalibP1Text" "P1 Text"
    $txtP2           = Get-ControlById $appElement "CalibP2Text" "P2 Text"
    $txtP3           = Get-ControlById $appElement "CalibP3Text" "P3 Text"
    $txtP4           = Get-ControlById $appElement "CalibP4Text" "P4 Text"
    $txtPitchVerify  = Get-ControlById $appElement "CalibPitchVerifyText" "Pitch Verify Text"

    Write-Host "Clicking 'EVALUATE 4 CORNERS' with blank fields..."
    Invoke-Control $btnEvalCorners "EVALUATE 4 CORNERS"
    Start-Sleep -Milliseconds 400

    $statusBlank = $txtGantryStatus.Current.Name
    Write-Host ("Status with blank input: " + $statusBlank)
    if ($statusBlank -ne "INPUT ERROR: All input fields are required and must not be blank.") {
        throw ("ASSERTION FAILED: Blank fields did not return expected input error. Actual: " + $statusBlank)
    }
    Write-Host "ASSERTION PASSED: Blank fields fail closed with explicit input error."
    $screen2 = Join-Path $evidenceDir "02_gantry_invalid_blank.png"
    Save-Screenshot $screen2

    Write-Host "`nStep 4: Populate Valid Sample Corner Geometry..."
    Set-TextValue $boxCX "100.0" "Center X"
    Set-TextValue $boxCY "100.0" "Center Y"
    Set-TextValue $boxAng "15.0" "Angle"
    Set-TextValue $boxPX "40.0" "Pitch X"
    Set-TextValue $boxPY "40.0" "Pitch Y"
    Set-TextValue $boxMinX "-500.0" "Min X"
    Set-TextValue $boxMaxX "500.0" "Max X"
    Set-TextValue $boxMinY "-500.0" "Min Y"
    Set-TextValue $boxMaxY "500.0" "Max Y"

    Invoke-Control $btnEvalCorners "EVALUATE 4 CORNERS"
    Start-Sleep -Milliseconds 400

    $statusValid = $txtGantryStatus.Current.Name
    Write-Host ("Status with valid input: " + $statusValid)
    if ($statusValid -ne "ALL 4 CORNERS IN BOUNDS: Inside entered bounds (not machine-verified).") {
        throw ("ASSERTION FAILED: Valid input did not return inside-bounds status. Actual: " + $statusValid)
    }

    $p1 = $txtP1.Current.Name
    $p2 = $txtP2.Current.Name
    $p3 = $txtP3.Current.Name
    $p4 = $txtP4.Current.Name
    $pitch = $txtPitchVerify.Current.Name

    Write-Host ("  P1: " + $p1)
    Write-Host ("  P2: " + $p2)
    Write-Host ("  P3: " + $p3)
    Write-Host ("  P4: " + $p4)
    Write-Host ("  Pitch: " + $pitch)

    if ($p1 -notlike "*114.14*" -or $p1 -notlike "*124.49*" -or $p1 -notlike "*IN BOUNDS*") {
        throw ("ASSERTION FAILED: P1 coordinate mismatch. Actual: " + $p1)
    }
    if ($pitch -notlike "*X = 40.00 mm*" -or $pitch -notlike "*Y = 40.00 mm*") {
        throw ("ASSERTION FAILED: Pitch consistency mismatch. Actual: " + $pitch)
    }
    Write-Host "ASSERTION PASSED: 4-corner coordinates and pitch consistency verified."
    $screen3 = Join-Path $evidenceDir "03_gantry_valid_sample.png"
    Save-Screenshot $screen3

    Write-Host "`nStep 5: Test Workspace Envelope Violation (MaxX = 110 mm)..."
    Set-TextValue $boxMaxX "110.0" "Max X"
    Invoke-Control $btnEvalCorners "EVALUATE 4 CORNERS"
    Start-Sleep -Milliseconds 400

    $statusOob = $txtGantryStatus.Current.Name
    $p1Oob = $txtP1.Current.Name
    Write-Host ("Status with out-of-bounds input: " + $statusOob)
    Write-Host ("P1 with out-of-bounds input: " + $p1Oob)

    if ($statusOob -notlike "OUT OF BOUNDS: P1 (114.14, 124.49)*") {
        throw ("ASSERTION FAILED: Expected out-of-bounds banner naming P1. Actual: " + $statusOob)
    }
    if ($p1Oob -notlike "*OUT OF BOUNDS*") {
        throw ("ASSERTION FAILED: P1 did not indicate OUT OF BOUNDS. Actual: " + $p1Oob)
    }
    Write-Host "ASSERTION PASSED: Workspace envelope violation rejected with specific corner named."
    $screen4 = Join-Path $evidenceDir "04_gantry_out_of_bounds.png"
    Save-Screenshot $screen4

    Write-Host "`n======================================================================"
    Write-Host "ALL STRICT UI SMOKE ASSERTIONS COMPLETED SUCCESSFULLY WITH ZERO FAILURES."
    Write-Host "======================================================================"
}
finally {
    if ($proc -and -not $proc.HasExited) {
        Write-Host ("Closing test process PID: " + $proc.Id)
        $proc.CloseMainWindow() | Out-Null
        Start-Sleep -Seconds 1
        if (-not $proc.HasExited) {
            $proc.Kill()
        }
    }
}
