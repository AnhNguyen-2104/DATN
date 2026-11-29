using OpenCvSharp;
using OpenCvSharp.WpfExtensions;
using PlateVision50.Vision;
using System;
using System.Globalization;
using System.IO;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Media.Imaging;

namespace PlateVision50;

public partial class MainWindow
{
    private readonly OfflineVideoEvaluationSession _offlineEvalSession = new();
    private bool _offlineEvalWindowHooked;
    private volatile bool _isWindowClosed;
    private string? _currentCalibVideoPath;

    private void EnsureWindowHooked()
    {
        if (!_offlineEvalWindowHooked)
        {
            this.Closing += (s, e) =>
            {
                _isWindowClosed = true;
                _offlineEvalSession.Cancel();
                _gantryMasterCts?.Cancel();
                _gantryMasterCts?.Dispose();
                _gantryMasterCts = null;
                try
                {
                    _offlineEvalSession.WorkerTask?.Wait(200);
                }
                catch { }
            };
            _offlineEvalWindowHooked = true;
        }
    }

    private async Task<bool> StartCalibVideoAsync(string path)
    {
        EnsureWindowHooked();
        if (!File.Exists(path))
        {
            if (CalibVideoStatusText != null)
                CalibVideoStatusText.Text = $"File not found: {path}";
            return false;
        }

        _currentCalibVideoPath = path;
        await _offlineEvalSession.StopAsync(timeoutMs: 300);

        if (CalibVideoEmptyNotice != null)
            CalibVideoEmptyNotice.Visibility = Visibility.Collapsed;
        if (CalibVideoStatusText != null)
            CalibVideoStatusText.Text = $"Loading: {Path.GetFileName(path)}...";

        int startGen = _offlineEvalSession.CurrentGeneration + 1;

        bool started = await _offlineEvalSession.StartAsync(
            () => new OpenCvVideoFrameSource(path),
            eval =>
            {
                if (_isWindowClosed || eval.Generation != _offlineEvalSession.CurrentGeneration)
                {
                    eval.AnnotatedOverlayMat?.Dispose();
                    return;
                }

                BitmapSource? bmp = null;
                if (eval.AnnotatedOverlayMat != null && !eval.AnnotatedOverlayMat.Empty())
                {
                    bmp = BitmapSourceConverter.ToBitmapSource(eval.AnnotatedOverlayMat);
                    bmp.Freeze();
                    eval.AnnotatedOverlayMat.Dispose();
                }

                Dispatcher.BeginInvoke(() =>
                {
                    if (_isWindowClosed || eval.Generation != _offlineEvalSession.CurrentGeneration)
                        return;

                    if (bmp != null)
                    {
                        if (CalibVideoPreview != null) CalibVideoPreview.Source = bmp;
                        if (OfflineEvalPreview != null) OfflineEvalPreview.Source = bmp;
                    }
                    if (CalibVideoStatusText != null && !string.IsNullOrEmpty(_currentCalibVideoPath))
                        CalibVideoStatusText.Text = $"Playing: {Path.GetFileName(_currentCalibVideoPath)} (Frame {eval.FrameIndex})";
                    if (eval.Result.Found)
                    {
                        string centroidStr = FormattableString.Invariant(
                            $"X = {eval.Result.CenterPxX:F1} px, Y = {eval.Result.CenterPxY:F1} px");
                        string angleStr = FormattableString.Invariant(
                            $"θ = {eval.Result.AngleDeg:F1}° (modulo 90°)");
                        string metricsStr = FormattableString.Invariant(
                            $"Latency: {eval.ProcessingLatencyMs} ms  |  Quality: {eval.Result.Confidence:P0} (Frame {eval.FrameIndex})");

                        if (CalibCentroidText != null) CalibCentroidText.Text = centroidStr;
                        if (CalibAngleText != null) CalibAngleText.Text = angleStr;
                        if (CalibMetricsText != null) CalibMetricsText.Text = metricsStr;

                        if (OfflineEvalCentroidText != null) OfflineEvalCentroidText.Text = $"Centroid: {centroidStr}";
                        if (OfflineEvalAngleText != null) OfflineEvalAngleText.Text = $"Tilt Angle {angleStr}";
                    }
                    else
                    {
                        if (CalibCentroidText != null) CalibCentroidText.Text = "X = — px, Y = — px [NO WORKPIECE]";
                        if (CalibAngleText != null) CalibAngleText.Text = "θ = —°";
                        if (CalibMetricsText != null) CalibMetricsText.Text = FormattableString.Invariant($"Latency: {eval.ProcessingLatencyMs} ms  |  Quality: 0% (Frame {eval.FrameIndex})");

                        if (OfflineEvalCentroidText != null) OfflineEvalCentroidText.Text = "Centroid: [NO WORKPIECE]";
                        if (OfflineEvalAngleText != null) OfflineEvalAngleText.Text = "Tilt Angle θ: —°";
                    }

                    if (OfflineEvalBenchmarkText != null)
                    {
                        OfflineEvalBenchmarkText.Text = FormattableString.Invariant(
                            $"Frames: {eval.FrameIndex}  |  Detected: {eval.DetectedCount}  |  Latency: {eval.ProcessingLatencyMs} ms");
                    }
                });
            },
            status =>
            {
                if (_isWindowClosed) return;
                int currentGen = _offlineEvalSession.CurrentGeneration;
                Dispatcher.BeginInvoke(() =>
                {
                    // Stale generation suppression: ignore callbacks from completed/cancelled prior generations
                    if (!_isWindowClosed && currentGen == _offlineEvalSession.CurrentGeneration && CalibVideoStatusText != null)
                    {
                        CalibVideoStatusText.Text = status;
                    }
                });
            },
            frameThrottleMs: 33,
            generateOverlay: true);

        return started;
    }

    private async void CalibLoadPath_Click(object sender, RoutedEventArgs e)
    {
        string path = CalibVideoPathBox?.Text?.Trim() ?? "";
        if (string.IsNullOrWhiteSpace(path))
        {
            if (CalibVideoStatusText != null)
                CalibVideoStatusText.Text = "Please specify a local video file path.";
            return;
        }
        if (!File.Exists(path))
        {
            if (CalibVideoStatusText != null)
                CalibVideoStatusText.Text = $"File not found: {path}";
            return;
        }
        await StartCalibVideoAsync(path);
    }

    private async void CalibOpenVideo_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            var dialog = new Microsoft.Win32.OpenFileDialog
            {
                Filter = "Video Files (*.avi;*.mp4;*.mkv)|*.avi;*.mp4;*.mkv|All Files (*.*)|*.*",
                Title = "Select Local Video for Calibration Evaluation"
            };
            if (dialog.ShowDialog(this) == true)
            {
                if (CalibVideoPathBox != null)
                    CalibVideoPathBox.Text = dialog.FileName;
                await StartCalibVideoAsync(dialog.FileName);
            }
        }
        catch (Exception ex)
        {
            if (CalibVideoStatusText != null)
                CalibVideoStatusText.Text = $"Dialog error: {ex.Message}";
        }
    }

    private async void CalibLoadDemo_Click(object sender, RoutedEventArgs e)
    {
        string demoPath = @"C:\Users\aml\Desktop\DEMO\1.avi";
        if (CalibVideoPathBox != null)
            CalibVideoPathBox.Text = demoPath;
        if (!File.Exists(demoPath))
        {
            if (CalibVideoStatusText != null)
                CalibVideoStatusText.Text = $"Demo video not found at {demoPath}. Please enter path or use BROWSE...";
            return;
        }
        await StartCalibVideoAsync(demoPath);
    }

    private async void CalibPlayPause_Click(object sender, RoutedEventArgs e)
    {
        string targetPath = CalibVideoPathBox?.Text?.Trim();
        if (string.IsNullOrWhiteSpace(targetPath) || !File.Exists(targetPath))
            targetPath = _currentCalibVideoPath;

        if (!string.IsNullOrWhiteSpace(targetPath) && File.Exists(targetPath))
        {
            await StartCalibVideoAsync(targetPath);
        }
        else
        {
            if (CalibVideoStatusText != null) CalibVideoStatusText.Text = "No valid video file loaded to replay.";
        }
    }

    private async void CalibStopVideo_Click(object sender, RoutedEventArgs e)
    {
        await _offlineEvalSession.StopAsync(timeoutMs: 500);
        if (!_isWindowClosed)
        {
            if (CalibCentroidText != null) CalibCentroidText.Text = "X = — px, Y = — px [STOPPED]";
            if (CalibAngleText != null) CalibAngleText.Text = "θ = —°";
            if (CalibMetricsText != null) CalibMetricsText.Text = "Latency: — ms  |  Quality: —";
            if (CalibVideoStatusText != null) CalibVideoStatusText.Text = "Video stopped.";
            if (CalibVideoEmptyNotice != null) CalibVideoEmptyNotice.Visibility = Visibility.Visible;
            if (CalibVideoPreview != null) CalibVideoPreview.Source = null;
        }
    }

    private void CalibEvaluateCorners_Click(object sender, RoutedEventArgs e)
    {
        if (CalibStatusBanner == null) return;

        // 1. Strict blank / whitespace check - fail closed
        if (string.IsNullOrWhiteSpace(CalibCenterXBox?.Text) ||
            string.IsNullOrWhiteSpace(CalibCenterYBox?.Text) ||
            string.IsNullOrWhiteSpace(CalibAngleBox?.Text) ||
            string.IsNullOrWhiteSpace(CalibPitchXBox?.Text) ||
            string.IsNullOrWhiteSpace(CalibPitchYBox?.Text) ||
            string.IsNullOrWhiteSpace(CalibBoundMinXBox?.Text) ||
            string.IsNullOrWhiteSpace(CalibBoundMaxXBox?.Text) ||
            string.IsNullOrWhiteSpace(CalibBoundMinYBox?.Text) ||
            string.IsNullOrWhiteSpace(CalibBoundMaxYBox?.Text))
        {
            CalibStatusBanner.Text = "INPUT ERROR: All input fields are required and must not be blank.";
            CalibStatusBanner.Foreground = DashBrush("#FF6E70");
            ResetCornerLabels();
            return;
        }

        // 2. Explicit parsing - no auto defaults
        double cx = 0.0, cy = 0.0, theta = 0.0, px = 0.0, py = 0.0;
        double minX = 0.0, maxX = 0.0, minY = 0.0, maxY = 0.0;
        bool parseOk =
            double.TryParse(CalibCenterXBox.Text.Trim(), NumberStyles.Float, CultureInfo.InvariantCulture, out cx) &&
            double.TryParse(CalibCenterYBox.Text.Trim(), NumberStyles.Float, CultureInfo.InvariantCulture, out cy) &&
            double.TryParse(CalibAngleBox.Text.Trim(), NumberStyles.Float, CultureInfo.InvariantCulture, out theta) &&
            double.TryParse(CalibPitchXBox.Text.Trim(), NumberStyles.Float, CultureInfo.InvariantCulture, out px) &&
            double.TryParse(CalibPitchYBox.Text.Trim(), NumberStyles.Float, CultureInfo.InvariantCulture, out py) &&
            double.TryParse(CalibBoundMinXBox.Text.Trim(), NumberStyles.Float, CultureInfo.InvariantCulture, out minX) &&
            double.TryParse(CalibBoundMaxXBox.Text.Trim(), NumberStyles.Float, CultureInfo.InvariantCulture, out maxX) &&
            double.TryParse(CalibBoundMinYBox.Text.Trim(), NumberStyles.Float, CultureInfo.InvariantCulture, out minY) &&
            double.TryParse(CalibBoundMaxYBox.Text.Trim(), NumberStyles.Float, CultureInfo.InvariantCulture, out maxY);

        if (!parseOk)
        {
            CalibStatusBanner.Text = "INPUT ERROR: All parameters must be valid numeric values.";
            CalibStatusBanner.Foreground = DashBrush("#FF6E70");
            ResetCornerLabels();
            return;
        }

        var inputs = new GantryCornerInputs(cx, cy, theta, px, py, minX, maxX, minY, maxY);
        var result = GantryCornerCalculator.Evaluate(inputs);

        CalibStatusBanner.Text = result.Status;
        CalibStatusBanner.Foreground = result.AllInBounds ? DashBrush("#39C7A2") : DashBrush("#FF6E70");

        if (result.IsValid && result.Corners.Count == 4)
        {
            var p1 = result.Corners[0];
            var p2 = result.Corners[1];
            var p3 = result.Corners[2];
            var p4 = result.Corners[3];

            if (CalibP1Text != null)
                CalibP1Text.Text = FormattableString.Invariant($"X = {p1.X_mm,8:F2} mm, Y = {p1.Y_mm,8:F2} mm  [{(p1.InBounds ? "IN BOUNDS" : "OUT OF BOUNDS")}]");
            if (CalibP2Text != null)
                CalibP2Text.Text = FormattableString.Invariant($"X = {p2.X_mm,8:F2} mm, Y = {p2.Y_mm,8:F2} mm  [{(p2.InBounds ? "IN BOUNDS" : "OUT OF BOUNDS")}]");
            if (CalibP3Text != null)
                CalibP3Text.Text = FormattableString.Invariant($"X = {p3.X_mm,8:F2} mm, Y = {p3.Y_mm,8:F2} mm  [{(p3.InBounds ? "IN BOUNDS" : "OUT OF BOUNDS")}]");
            if (CalibP4Text != null)
                CalibP4Text.Text = FormattableString.Invariant($"X = {p4.X_mm,8:F2} mm, Y = {p4.Y_mm,8:F2} mm  [{(p4.InBounds ? "IN BOUNDS" : "OUT OF BOUNDS")}]");

            if (CalibPitchVerifyText != null)
            {
                CalibPitchVerifyText.Text = FormattableString.Invariant(
                    $"Calculated pitch / arithmetic consistency: X = {result.CalculatedPitchX_mm:F2} mm, Y = {result.CalculatedPitchY_mm:F2} mm");
                CalibPitchVerifyText.Foreground = DashBrush("#39C7A2");
            }
        }
        else
        {
            ResetCornerLabels();
        }
    }

    private void CalibClearCorners_Click(object sender, RoutedEventArgs e)
    {
        if (CalibCenterXBox != null) CalibCenterXBox.Text = "";
        if (CalibCenterYBox != null) CalibCenterYBox.Text = "";
        if (CalibAngleBox != null) CalibAngleBox.Text = "";
        if (CalibPitchXBox != null) CalibPitchXBox.Text = "";
        if (CalibPitchYBox != null) CalibPitchYBox.Text = "";
        if (CalibBoundMinXBox != null) CalibBoundMinXBox.Text = "";
        if (CalibBoundMaxXBox != null) CalibBoundMaxXBox.Text = "";
        if (CalibBoundMinYBox != null) CalibBoundMinYBox.Text = "";
        if (CalibBoundMaxYBox != null) CalibBoundMaxYBox.Text = "";

        if (CalibStatusBanner != null)
        {
            CalibStatusBanner.Text = "EVALUATION: PENDING INPUT (Enter all parameters and click EVALUATE)";
            CalibStatusBanner.Foreground = DashBrush("#F4BB45");
        }
        ResetCornerLabels();
    }

    private void ResetCornerLabels()
    {
        if (CalibP1Text != null) CalibP1Text.Text = "P1: —";
        if (CalibP2Text != null) CalibP2Text.Text = "P2: —";
        if (CalibP3Text != null) CalibP3Text.Text = "P3: —";
        if (CalibP4Text != null) CalibP4Text.Text = "P4: —";
        if (CalibPitchVerifyText != null)
        {
            CalibPitchVerifyText.Text = "Calculated pitch / arithmetic consistency: —";
            CalibPitchVerifyText.Foreground = DashBrush("#92AABE");
        }
    }

    // Retain legacy handlers for QA backward compatibility
    private async void OpenOfflineEvalVideo_Click(object sender, RoutedEventArgs e)
    {
        var dialog = new Microsoft.Win32.OpenFileDialog
        {
            Filter = "Video Files (*.avi;*.mp4;*.mkv)|*.avi;*.mp4;*.mkv|All Files (*.*)|*.*",
            Title = "Select Local Video for Offline Evaluation"
        };
        if (dialog.ShowDialog() == true)
        {
            await StartCalibVideoAsync(dialog.FileName);
        }
    }

    private async void StopOfflineEvalVideo_Click(object sender, RoutedEventArgs e)
    {
        CalibStopVideo_Click(sender, e);
    }

    private GantryMasterEnableController? _gantryMasterController;
    private CancellationTokenSource? _gantryMasterCts;
    private bool _isGantryMasterBusy;

    // Hard client-side safety gate: uncommissioned by default (const false)
    public const bool ClientGantryMasterCommissioningApproved = false;

    public void DisarmPendingGantryMasterRequests()
    {
        _gantryMasterCts?.Cancel();
        _gantryMasterCts?.Dispose();
        _gantryMasterCts = null;
    }

    private GantryMasterEnableController GetGantryMasterController() =>
        _gantryMasterController ??= new GantryMasterEnableController(LineMailboxGateway.Instance.Transport);

    private void SetGantryMasterButtonsBusy(bool busy)
    {
        _isGantryMasterBusy = busy;
        if (GantryMasterOnBtn != null) GantryMasterOnBtn.IsEnabled = !busy && ClientGantryMasterCommissioningApproved;
        if (GantryMasterOffBtn != null) GantryMasterOffBtn.IsEnabled = !busy && ClientGantryMasterCommissioningApproved;
        if (GantryMasterRefreshBtn != null) GantryMasterRefreshBtn.IsEnabled = !busy && !AppHardwareCapabilities.IsOfflineCalibration;
    }

    internal void UpdateGantryMasterUiState(LineStatus? lineStatus = null)
    {
        if (GantryMasterOnBtn == null || GantryMasterOffBtn == null || GantryMasterRefreshBtn == null)
            return;

        if (AppHardwareCapabilities.IsOfflineCalibration)
        {
            GantryMasterOnBtn.IsEnabled = false;
            GantryMasterOffBtn.IsEnabled = false;
            GantryMasterRefreshBtn.IsEnabled = false;
            if (GantryMasterGateText != null)
                GantryMasterGateText.Text = "OFFLINE CALIBRATION: Zero ADS sockets / writes. Live master enable locked.";
            if (GantryMasterStatusText != null)
                GantryMasterStatusText.Text = "COMMAND ECHO: UNKNOWN (NO SNAPSHOT / OFFLINE)";
            if (GantryMasterOverrideText != null)
                GantryMasterOverrideText.Text = "OVERRIDES: STALE / UNKNOWN (SNAPSHOT INVALID)";
            return;
        }

        bool connected = LineMailboxGateway.Instance.Transport.IsConnected && LineMailboxGateway.Instance.Transport.IsInRunState;
        GantryMasterRefreshBtn.IsEnabled = connected && !_isGantryMasterBusy;

        var ctrl = GetGantryMasterController();
        var status = ctrl.ReadCurrentStatus();

        if (GantryMasterStatusText != null)
            GantryMasterStatusText.Text = status.StateDescription;
        if (GantryMasterOverrideText != null)
            GantryMasterOverrideText.Text = status.OverrideDescription;

        if (!ClientGantryMasterCommissioningApproved)
        {
            GantryMasterOnBtn.IsEnabled = false;
            GantryMasterOffBtn.IsEnabled = false;
            if (GantryMasterGateText != null)
                GantryMasterGateText.Text = "COMMISSIONING PENDING: Client safety gate locked. Physical Z-hold unverified.";
            return;
        }

        bool canDispatch = connected && status.Permit && status.IdleVerified && status.SnapshotValid && !status.Busy && !_isGantryMasterBusy;
        GantryMasterOnBtn.IsEnabled = canDispatch;
        GantryMasterOffBtn.IsEnabled = canDispatch;

        if (GantryMasterGateText != null)
        {
            GantryMasterGateText.Text = canDispatch
                ? "COMMISSIONED: Ready for Master Enable commands."
                : ("REMOTE GATE LOCKED: " + (status.Busy ? "Busy" : !status.Permit ? "Permit closed" : !status.IdleVerified ? "Not idle" : "Snapshot stale"));
        }
    }

    private async void GantryMasterOn_Click(object sender, RoutedEventArgs e)
    {
        EnsureWindowHooked();
        if (!ClientGantryMasterCommissioningApproved || !AppHardwareCapabilities.AllowAdsWrites)
        {
            if (GantryMasterGateText != null)
                GantryMasterGateText.Text = "COMMISSIONING PENDING: Client safety gate locked. Physical Z-hold unverified.";
            return;
        }

        try
        {
            _gantryMasterCts?.Cancel();
            _gantryMasterCts?.Dispose();
            _gantryMasterCts = new CancellationTokenSource();
            var token = _gantryMasterCts.Token;
            var ctrl = GetGantryMasterController();
            SetGantryMasterButtonsBusy(true);

            var res = await Task.Run(() => ctrl.RequestMasterEnableAsync(true, token), token);
            var status = ctrl.ReadCurrentStatus();

            if (GantryMasterStatusText != null)
                GantryMasterStatusText.Text = status.StateDescription;
            if (GantryMasterOverrideText != null)
                GantryMasterOverrideText.Text = status.OverrideDescription;
            if (GantryMasterGateText != null && !res.Success)
                GantryMasterGateText.Text = res.Message;
        }
        catch (OperationCanceledException)
        {
            if (GantryMasterStatusText != null)
                GantryMasterStatusText.Text = "COMMAND CANCELED";
        }
        catch (Exception ex)
        {
            if (GantryMasterStatusText != null)
                GantryMasterStatusText.Text = "MASTER ENABLE ERROR: " + ex.Message;
        }
        finally
        {
            SetGantryMasterButtonsBusy(false);
            UpdateGantryMasterUiState();
        }
    }

    private async void GantryMasterOff_Click(object sender, RoutedEventArgs e)
    {
        EnsureWindowHooked();
        if (!ClientGantryMasterCommissioningApproved || !AppHardwareCapabilities.AllowAdsWrites)
        {
            if (GantryMasterGateText != null)
                GantryMasterGateText.Text = "COMMISSIONING PENDING: Client safety gate locked. Physical Z-hold unverified.";
            return;
        }

        try
        {
            _gantryMasterCts?.Cancel();
            _gantryMasterCts?.Dispose();
            _gantryMasterCts = new CancellationTokenSource();
            var token = _gantryMasterCts.Token;
            var ctrl = GetGantryMasterController();
            SetGantryMasterButtonsBusy(true);

            var res = await Task.Run(() => ctrl.RequestMasterEnableAsync(false, token), token);
            var status = ctrl.ReadCurrentStatus();

            if (GantryMasterStatusText != null)
                GantryMasterStatusText.Text = status.StateDescription;
            if (GantryMasterOverrideText != null)
                GantryMasterOverrideText.Text = status.OverrideDescription;
            if (GantryMasterGateText != null && !res.Success)
                GantryMasterGateText.Text = res.Message;
        }
        catch (OperationCanceledException)
        {
            if (GantryMasterStatusText != null)
                GantryMasterStatusText.Text = "COMMAND CANCELED";
        }
        catch (Exception ex)
        {
            if (GantryMasterStatusText != null)
                GantryMasterStatusText.Text = "MASTER ENABLE ERROR: " + ex.Message;
        }
        finally
        {
            SetGantryMasterButtonsBusy(false);
            UpdateGantryMasterUiState();
        }
    }

    private async void GantryMasterRefresh_Click(object sender, RoutedEventArgs e)
    {
        EnsureWindowHooked();
        if (!AppHardwareCapabilities.AllowAdsWrites)
        {
            if (GantryMasterGateText != null)
                GantryMasterGateText.Text = "OFFLINE CALIBRATION: Zero ADS sockets / writes. Live master enable locked.";
            return;
        }

        try
        {
            _gantryMasterCts?.Cancel();
            _gantryMasterCts?.Dispose();
            _gantryMasterCts = new CancellationTokenSource();
            var token = _gantryMasterCts.Token;
            var ctrl = GetGantryMasterController();
            SetGantryMasterButtonsBusy(true);

            bool ok = await Task.Run(() => ctrl.RequestRefreshAsync(token), token);
            var status = ctrl.ReadCurrentStatus();
            if (GantryMasterStatusText != null)
                GantryMasterStatusText.Text = status.StateDescription;
            if (GantryMasterOverrideText != null)
                GantryMasterOverrideText.Text = status.OverrideDescription;
        }
        catch (OperationCanceledException)
        {
            // Canceled
        }
        catch (Exception ex)
        {
            if (GantryMasterStatusText != null)
                GantryMasterStatusText.Text = "REFRESH ERROR: " + ex.Message;
        }
        finally
        {
            SetGantryMasterButtonsBusy(false);
            UpdateGantryMasterUiState();
        }
    }
}
