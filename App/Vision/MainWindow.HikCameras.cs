using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media.Imaging;
using OpenCvSharp;
using OpenCvSharp.WpfExtensions;
using PlateVision50.Vision;

namespace PlateVision50;

// Two Hikrobot GigE cameras, each opened directly by IP through the Hikrobot SDK on a
// chosen PC network adapter. No SDK enumeration is used, so VPN/virtual adapters
// (Tailscale, Parsec) cannot break discovery, and the stream destination (SCDA) is
// always the selected NIC. USB / Basler capture was removed on 2026-12-15.
// Camera and NIC IP settings are never changed by this application.
public partial class MainWindow
{
    private const int CameraCount = 2;
    private readonly HikDirectIpCamera?[] _cams = new HikDirectIpCamera?[CameraCount];
    private readonly long[] _lastCamFrame = new long[CameraCount];
    private readonly DateTime[] _lastCamFrameUtc = new DateTime[CameraCount];
    private int _viewCam;
    private bool _pendingViewClear;
    private readonly string _cameraConfigFile = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
        "PlateVision50_V2", "hik_cameras.txt");

    private bool AnyCameraOpen => _cams.Any(c => c?.IsOpen == true);

    /// <summary>START is allowed only for video or fresh CAM 1 selected as the main view.</summary>
    private bool CanStartTracking => CameraViewPolicy.CanStartTracking(
        _video != null, _viewCam, _cams[0]?.IsOpen == true, CameraFresh(CameraViewPolicy.GantryCameraIndex));

    /// <summary>True when camera i delivered a frame within the last 3 s.</summary>
    private bool CameraFresh(int i) => CameraViewPolicy.IsFresh(
        _cams[i]?.IsOpen == true, _lastCamFrame[i], _lastCamFrameUtc[i], DateTime.UtcNow);

    private void ClearMainPreview(string reason)
    {
        Preview.Source = null;
        PlateOverlay.Children.Clear();
        _overlayDetections = Array.Empty<PlateResult>();
        _labelPlacements.Reset();
        FrameInfo.Text = reason;
    }

    private void ClearSlotUi(int i, string reason)
    {
        _lastCamFrame[i] = 0;
        _lastCamFrameUtc[i] = default;
        SetStationImage(i, null);
        if (i == _viewCam && _video == null) ClearMainPreview(reason);
        if (i != _viewCam)
        {
            SecondaryPreview.Source = null;
            SecondaryInfo.Text = string.Empty;
            SecondaryPreviewPanel.Visibility = Visibility.Collapsed;
        }
    }

    private string CameraSourceText(int i) =>
        _cams[i] == null ? $"CAM {i + 1} DISCONNECTED" : $"CAM {i + 1}  {_cams[i]!.CameraIp}";

    /// <summary>Fixed station mapping: Station 01 / Gantry = CAM 1, Station 02 / SCARA = CAM 2.</summary>
    private void SetStationImage(int i, BitmapSource? bmp)
    {
        if (i == 0) { OverviewCam1Image.Source = bmp; GantryCam1Image.Source = bmp; }
        else { OverviewCam2Image.Source = bmp; ScaraCam2Image.Source = bmp; }
    }

    private string CameraLiveSummary() =>
        string.Join("  ", Enumerable.Range(0, CameraCount)
            .Select(i => $"CAM {i + 1}: " + (_cams[i]?.IsOpen == true
                ? (CameraFresh(i) ? "LIVE" : "CONNECTED / NO FRAME")
                : "OFF")));

    private (TextBox ip, TextBox host, TextBlock status) CamUi(int i) =>
        i == 0 ? (Cam1IpBox, Cam1HostBox, Cam1StatusText) : (Cam2IpBox, Cam2HostBox, Cam2StatusText);

    private string? InitHikCameras()
    {
        string? warning = null;
        try
        {
            if (File.Exists(_cameraConfigFile))
            {
                var lines = File.ReadAllLines(_cameraConfigFile);
                for (int i = 0; i < CameraCount; i++)
                {
                    if (lines.Length <= i * 2 + 1) break;
                    var ui = CamUi(i);
                    if (IPAddress.TryParse(lines[i * 2].Trim(), out _)) ui.ip.Text = lines[i * 2].Trim();
                    if (IPAddress.TryParse(lines[i * 2 + 1].Trim(), out _)) ui.host.Text = lines[i * 2 + 1].Trim();
                }
            }
        }
        catch (Exception ex) { warning = "Camera settings: " + ex.Message; }
        CameraViewPicker.SelectedIndex = 0;
        UpdateCameraStatusUi();
        return warning;
    }

    private void SaveCameraConfig()
    {
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(_cameraConfigFile)!);
            File.WriteAllLines(_cameraConfigFile, Enumerable.Range(0, CameraCount).SelectMany(i =>
            {
                var ui = CamUi(i);
                return new[] { ui.ip.Text.Trim(), ui.host.Text.Trim() };
            }));
        }
        catch { /* settings persistence is best-effort */ }
    }

    private static IPAddress ParseIpv4(string text, string what)
    {
        if (!IPAddress.TryParse(text.Trim(), out var a) || a.AddressFamily != AddressFamily.InterNetwork)
            throw new ArgumentException($"{what} '{text}' is not a valid IPv4 address.");
        return a;
    }

    private static bool IsLocalAddress(IPAddress a) => NetworkInterface.GetAllNetworkInterfaces()
        .SelectMany(n => n.GetIPProperties().UnicastAddresses)
        .Any(u => u.Address.Equals(a));

    /// <summary>
    /// Disposes slot i and clears it only when the worker stopped and the native handle closed.
    /// Returns false while busy so the slot and handle stay owned (no second control handle).
    /// </summary>
    private bool TryDisposeSlot(int i, out string error)
    {
        error = "";
        var cam = _cams[i];
        if (cam == null) return true;
        if (!cam.TryDispose(TimeSpan.FromSeconds(2), out error)) return false;
        _cams[i] = null;
        _lastCamFrame[i] = 0;
        _lastCamFrameUtc[i] = default;
        return true;
    }

    /// <summary>Opens camera slot i (0 = CAM 1, 1 = CAM 2). Throws on failure.</summary>
    private void OpenCameraSlot(int i)
    {
        var ui = CamUi(i);
        var cam = ParseIpv4(ui.ip.Text, $"CAM {i + 1} IP");
        var host = ParseIpv4(ui.host.Text, $"CAM {i + 1} PC IP");
        if (!IsLocalAddress(host))
            throw new ArgumentException($"PC IP {host} is not configured on any network adapter. IP settings are never changed automatically.");
        for (int j = 0; j < CameraCount; j++)
            if (j != i && _cams[j]?.IsOpen == true && _cams[j]!.CameraIp == cam.ToString())
                throw new ArgumentException($"{cam} is already open as CAM {j + 1}.");

        var current = _cams[i];
        bool sameCamera = current != null && current.CameraIp == cam.ToString();
        // Healthy same camera+host is idempotent. Faulted/stalled or different NIC must reopen.
        if (sameCamera && current!.HostIp == host.ToString() && current.IsHealthy && CameraFresh(i))
            return;

        if (sameCamera)
        {
            // One control handle per camera: only reopen after the old worker/handle really closed.
            if (!TryDisposeSlot(i, out var closeError))
            {
                ClearSlotUi(i, $"CAM {i + 1}: {closeError}");
                throw new InvalidOperationException(
                    $"CAM {i + 1} {closeError} Wait and retry CONNECT; keep the old slot until it stops.");
            }
            ClearSlotUi(i, $"CAM {i + 1} reconnecting");
            var replacement = new HikDirectIpCamera(cam.ToString(), host.ToString());
            try { replacement.Open(); }
            catch { replacement.Dispose(); throw; }
            _cams[i] = replacement;
        }
        else
        {
            // Different physical camera: open the new one before releasing the old slot.
            var next = new HikDirectIpCamera(cam.ToString(), host.ToString());
            try { next.Open(); }
            catch { next.Dispose(); throw; }
            if (!TryDisposeSlot(i, out var closeError))
            {
                next.Dispose();
                ClearSlotUi(i, $"CAM {i + 1}: {closeError}");
                throw new InvalidOperationException(
                    $"CAM {i + 1} old {closeError} New camera closed; retry CONNECT after it stops.");
            }
            _cams[i] = next;
        }
        _lastCamFrame[i] = 0;
        _lastCamFrameUtc[i] = default;
    }

    private void ConnectSlots(params int[] slots)
    {
        StopTrackingForSourceChange();
        StopVideo(); _paused = false;
        _stillImageLoaded = false;
        var errors = new List<string>();
        foreach (int i in slots)
        {
            try
            {
                OpenCameraSlot(i);
            }
            catch (Exception ex)
            {
                errors.Add($"CAM {i + 1}: " + ex.Message);
                if (_cams[i]?.IsOpen != true)
                {
                    _cams[i]?.Dispose(); _cams[i] = null;
                    ClearSlotUi(i, $"CAM {i + 1} failed to connect");
                }
            }
        }
        SaveCameraConfig();
        int resolved = ResolveViewAfterConnect();
        if (resolved != _viewCam) CameraViewPicker.SelectedIndex = resolved;
        if (AnyCameraOpen)
        {
            _timer.Start();
            MainNavigation.SelectedIndex = 1;
        }
        else
        {
            _timer.Stop();
            if (_video == null) ClearMainPreview("No camera connected");
        }
        ResetDetectionHud(); RefreshCaptureMode(); UpdateCameraStatusUi(); UpdateStationOverviewVision();
        StatusText.Text = errors.Count == 0
            ? $"Camera open: {CameraLiveSummary()}. START DETECTION is enabled only when CAM 1 is selected and fresh."
            : string.Join(" | ", errors) + (AnyCameraOpen ? "   (" + CameraLiveSummary() + ")" : "");
    }

    private int ResolveViewAfterConnect()
    {
        var open = new bool[CameraCount];
        for (int i = 0; i < CameraCount; i++) open[i] = _cams[i]?.IsOpen == true;
        return CameraViewPolicy.ResolveViewAfterConnect(_viewCam, open);
    }

    private void ConnectAllCameras_Click(object sender, RoutedEventArgs e) => ConnectSlots(0, 1);
    private void ConnectCam1_Click(object sender, RoutedEventArgs e) => ConnectSlots(0);
    private void ConnectCam2_Click(object sender, RoutedEventArgs e) => ConnectSlots(1);

    private void DisposeAllCameras()
    {
        for (int i = 0; i < CameraCount; i++)
        {
            // A busy worker keeps its slot and native handle; never discard an open control handle.
            if (!TryDisposeSlot(i, out _)) continue;
        }
        SecondaryPreview.Source = null;
        SecondaryPreviewPanel.Visibility = Visibility.Collapsed;
        SetStationImage(1, null);
        if (_video == null) SetStationImage(0, null);
    }

    private void DisconnectCameras_Click(object sender, RoutedEventArgs e)
    {
        StopTrackingForSourceChange();
        DisposeAllCameras();
        _stillImageLoaded = false;
        _pendingViewClear = false;
        if (_video == null) _timer.Stop();
        _paused = false;
        RefreshCaptureMode(); UpdateCameraStatusUi();
        if (_video == null) { Preview.Source = null; FrameInfo.Text = "Cameras disconnected"; }
        UpdateStationOverviewVision();
        bool busy = _cams.Any(c => c != null);
        StatusText.Text = busy
            ? "Disconnect requested, but a busy camera worker kept its control handle; retry DISCONNECT or close the app."
            : "Cameras disconnected; tracking stopped.";
    }

    private async void ScanCameras_Click(object sender, RoutedEventArgs e)
    {
        // Read-only GVCP discovery on each configured PC adapter; fills the camera IP
        // only when exactly one camera answers on that adapter.
        var report = new List<string>();
        for (int i = 0; i < CameraCount; i++)
        {
            var ui = CamUi(i);
            try
            {
                var host = ParseIpv4(ui.host.Text, $"CAM {i + 1} PC IP");
                var found = await GvcpDiscovery.ScanAsync(host.ToString(), 950);
                if (found.Count == 1) ui.ip.Text = found[0];
                report.Add($"CAM {i + 1} via {host}: " + (found.Count == 0 ? "no camera" : string.Join(", ", found)));
            }
            catch (Exception ex) { report.Add($"CAM {i + 1}: " + ex.Message); }
        }
        SaveCameraConfig();
        StatusText.Text = "GVCP scan: " + string.Join(" | ", report);
    }

    private void CameraViewPicker_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (CameraViewPicker.SelectedIndex < 0) return;
        int next = Math.Clamp(CameraViewPicker.SelectedIndex, 0, CameraCount - 1);
        if (next == _viewCam) return;
        _viewCam = next;
        _pendingViewClear = true;
        // Overlay labels belong to the previous main camera; clear them and the old image.
        _labelPlacements.Reset();
        _overlayDetections = Array.Empty<PlateResult>();
        PlateOverlay.Children.Clear();
        if (_video == null && !_stillImageLoaded)
        {
            ClearMainPreview($"CAM {next + 1} - no frame yet");
            // CAM 1 tracking is only valid while VIEW = CAM 1 is live; switching view disarms it.
            if (_viewCam != CameraViewPolicy.GantryCameraIndex || _trackingEnabled)
                StopTrackingForSourceChange();
        }
        else if (_stillImageLoaded)
        {
            _pendingViewClear = false;
            if (_viewCam != CameraViewPolicy.GantryCameraIndex) StopTrackingForSourceChange();
        }
        ResetDetectionHud();
        RefreshCaptureMode();
        UpdateCameraStatusUi();
        UpdateStationOverviewVision();
    }

    /// <summary>Called from the UI timer: main view = selected camera, the other one in the small preview.</summary>
    private void TickCameras()
    {
        bool showSecondary = false;
        for (int i = 0; i < CameraCount; i++)
        {
            var cam = _cams[i];
            if (cam == null) continue;
            bool fresh = CameraFresh(i);
            bool shouldShowSecondary = CameraViewPolicy.ShouldShowSecondary(i, _viewCam, cam.IsOpen, fresh);
            if (shouldShowSecondary) showSecondary = true;
            long frameId = cam.FrameNumber;
            if (frameId <= _lastCamFrame[i])
            {
                if (i == _viewCam && !string.IsNullOrEmpty(cam.LastError))
                    StatusText.Text = $"CAM {i + 1}: " + cam.LastError;
                continue;
            }
            using var image = cam.CloneLatestFrame();
            if (image == null || image.Empty()) continue;
            _lastCamFrame[i] = frameId;
            _lastCamFrameUtc[i] = DateTime.UtcNow;
            string label = $"CAM {i + 1}  HIK {cam.CameraIp}  #{frameId}";
            string key = "HIK/" + cam.CameraIp;
            if (i == _viewCam)
            {
                _pendingViewClear = false;
                if (CameraViewPolicy.ShouldRunDetection(_video != null, _viewCam, _trackingEnabled, i, true))
                    ProcessFrame(image, label, true, key);
                else
                {
                    if (_trackingEnabled && i != CameraViewPolicy.GantryCameraIndex) StopTrackingForSourceChange();
                    PreviewOnly(image, label);
                }
                // Main view camera: station panel shows the same (annotated) bitmap.
                SetStationImage(i, Preview.Source as BitmapSource);
            }
            else
            {
                // CAM 2 / secondary camera is view-only: no detector, tracker, trigger or audit CSV.
                SetStationImage(i, ShowSecondary(image, label));
            }
        }
        if (!showSecondary && _viewCam != CameraViewPolicy.GantryCameraIndex)
        {
            SecondaryPreview.Source = null;
            SecondaryInfo.Text = string.Empty;
        }
        SecondaryPreviewPanel.Visibility = showSecondary ? Visibility.Visible : Visibility.Collapsed;
        // Fail closed when the main view has no fresh frame: clear old image, disarm tracking, block START.
        if (_video == null && !CameraFresh(_viewCam))
        {
            if (_pendingViewClear || Preview.Source != null)
            {
                _pendingViewClear = false;
                ClearMainPreview(_cams[_viewCam] == null
                    ? $"CAM {_viewCam + 1} disconnected"
                    : $"CAM {_viewCam + 1} - NO FRAME (stale)");
            }
            if (_trackingEnabled) StopTrackingForSourceChange();
        }
        UpdateCameraStatusUi();
        UpdateStationOverviewVision();
        RefreshCaptureMode();
    }

    private BitmapSource ShowSecondary(Mat image, string label)
    {
        double scale = Math.Min(1.0, 960.0 / Math.Max(1, image.Width));
        using var small = new Mat();
        Cv2.Resize(image, small, new OpenCvSharp.Size(0, 0), scale, scale, InterpolationFlags.Area);
        var bmp = BitmapSourceConverter.ToBitmapSource(small); bmp.Freeze();
        SecondaryPreview.Source = bmp;
        SecondaryInfo.Text = label + "  |  " + image.Width + "x" + image.Height;
        return bmp;
    }

    private void UpdateCameraStatusUi()
    {
        for (int i = 0; i < CameraCount; i++)
        {
            var ui = CamUi(i);
            var cam = _cams[i];
            string state = cam == null ? "DISCONNECTED"
                : _lastCamFrame[i] == 0 ? "CONNECTED - waiting for frame"
                : (DateTime.UtcNow - _lastCamFrameUtc[i]).TotalSeconds > 3 ? "NO FRAME (stale)"
                : "LIVE  #" + _lastCamFrame[i];
            if (cam != null && !string.IsNullOrEmpty(cam.LastError)) state += "  |  " + cam.LastError;
            ui.status.Text = state;
        }
    }
}
