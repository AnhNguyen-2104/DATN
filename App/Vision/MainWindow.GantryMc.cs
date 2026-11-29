using System;
using System.ComponentModel;
using System.Globalization;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Threading;
using PlateVision50.Mc;
using PlateVision50.Vision;

namespace PlateVision50;

public partial class MainWindow
{
    private readonly object _mcGate = new();
    private Mc3eClient? _mcClient;
    private DispatcherTimer? _mcPollTimer;
    private bool _mcPollBusy;
    private bool _mcPublishBusy;
    private bool _mcPoseArmed;
    private GantryMcStatus? _dashMcStatus;

    private void McWindow_Loaded(object sender, RoutedEventArgs e)
    {
        McRefreshButton.IsEnabled = true;
        McPoseArmCheck.IsEnabled = true;
        SetMcOffline("enter the Master/Gantry-confirmed IP and port, then press REFRESH.");
        UpdateMcPublishEnabled();
    }

    private void McWindow_Closing(object sender, CancelEventArgs e)
    {
        _closing = true;
        DisconnectMc();
    }

    private void McRefresh_Click(object sender, RoutedEventArgs e) => _ = RefreshMcStatusAsync();

    private void McPublishPose_Click(object sender, RoutedEventArgs e) => _ = PublishMcPoseAsync();

    private void McPoseArm_Checked(object sender, RoutedEventArgs e)
    {
        if (!TryValidatePublishInputs(out string reason))
        {
            _mcPoseArmed = false;
            McPoseArmCheck.IsChecked = false;
            SetMcMessage("Arm refused: " + reason, error: true);
            return;
        }

        _mcPoseArmed = true;
        UpdateMcPublishEnabled();
    }

    private void McPoseArm_Unchecked(object sender, RoutedEventArgs e)
    {
        _mcPoseArmed = false;
        UpdateMcPublishEnabled();
    }

    /// <summary>All preconditions for a pose publish; also used to enable the buttons.</summary>
    private bool TryValidatePublishInputs(out string reason)
    {
        if (_video != null)
        {
            reason = "pose publish is disabled in demo/video mode.";
            return false;
        }
        if (!_last.Found)
        {
            reason = "no valid vision pose (_lastBelt) is available yet.";
            return false;
        }
        if (!TryParseLimits(out _, out string limitError))
        {
            reason = limitError;
            return false;
        }
        if (!TryReadCalibration(out GantryCalibration? calibration, out string calibrationError))
        {
            reason = calibrationError;
            return false;
        }
        try
        {
            GantryPoseMapping.FromBelt(calibration, _lastBelt.Xmm, _lastBelt.Ymm, _lastBelt.ThetaDeg);
        }
        catch (Exception ex)
        {
            reason = ex.Message;
            return false;
        }
        if (_mcClient?.IsConnected != true)
        {
            reason = "MC is not connected. Press REFRESH first.";
            return false;
        }
        reason = string.Empty;
        return true;
    }

    private async Task RefreshMcStatusAsync()
    {
        if (_closing) return;
        if (_mcPublishBusy)
        {
            SetMcMessage("Refresh skipped: a pose publish is in progress.", error: true);
            return;
        }

        if (!TryReadEndpoint(out string host, out int port, out string endpointError))
        {
            DisconnectMc();
            SetMcOffline(endpointError);
            UpdateMcPublishEnabled();
            return;
        }

        McRefreshButton.IsEnabled = false;
        try
        {
            var (client, status) = await Task.Run(() =>
            {
                var c = new Mc3eClient(host, port, 1500);
                try
                {
                    c.Connect();
                    var s = GantryMcStatus.Read(c);
                    return (c, s);
                }
                catch
                {
                    c.Dispose();
                    throw;
                }
            });

            lock (_mcGate)
            {
                var old = _mcClient;
                _mcClient = client;
                try { old?.Dispose(); } catch { }
            }

            ApplyMcStatus(status);
            StartMcPollTimer();
        }
        catch (Exception ex)
        {
            DisconnectMc();
            SetMcOffline(ex.Message);
        }
        finally
        {
            McRefreshButton.IsEnabled = true;
            UpdateMcPublishEnabled();
        }
    }

    private async void McPollTick(object? sender, EventArgs e)
    {
        if (_closing || _mcPollBusy) return;
        var client = _mcClient;
        if (client is null)
        {
            _mcPollTimer?.Stop();
            return;
        }

        _mcPollBusy = true;
        try
        {
            var status = await Task.Run(() => GantryMcStatus.Read(client));
            ApplyMcStatus(status);
        }
        catch (Exception ex)
        {
            bool replaced;
            lock (_mcGate) replaced = !ReferenceEquals(_mcClient, client);
            if (!replaced)
            {
                DisconnectMc();
                SetMcOffline(ex.Message);
            }
        }
        finally
        {
            _mcPollBusy = false;
            UpdateMcPublishEnabled();
        }
    }

    private async Task PublishMcPoseAsync()
    {
        if (!_mcPoseArmed)
        {
            SetMcMessage("Publish refused: pose publish is not armed.", error: true);
            return;
        }

        if (_video != null)
        {
            SetMcMessage("Publish refused: demo/video mode never writes to the PLC.", error: true);
            return;
        }

        if (!_last.Found)
        {
            SetMcMessage("Publish refused: no valid vision pose (_lastBelt).", error: true);
            return;
        }

        if (!TryParseLimits(out var limits, out string limitError))
        {
            SetMcMessage("Publish refused: " + limitError, error: true);
            return;
        }

        if (!TryReadCalibration(out GantryCalibration? calibration, out string calibrationError))
        {
            SetMcMessage("Publish refused: " + calibrationError, error: true);
            return;
        }

        var belt = _lastBelt;
        GantryPose pose;
        try
        {
            pose = GantryPoseMapping.FromBelt(calibration, belt.Xmm, belt.Ymm, belt.ThetaDeg);
        }
        catch (Exception ex)
        {
            SetMcMessage("Pose rejected: " + ex.Message, error: true);
            return;
        }

        var client = _mcClient;
        if (client is null || !client.IsConnected)
        {
            SetMcMessage("Publish refused: MC is not connected. Press REFRESH first.", error: true);
            return;
        }

        var confirm = MessageBox.Show(
            "Publish this vision pose to the Gantry PLC?\n\n" +
            $"Xc  = {pose.Xc01Um}  (0.1 µm)\n" +
            $"Yc  = {pose.Yc01Um}  (0.1 µm)\n" +
            $"Theta = {pose.Theta001Deg}  (0.01°)\n" +
            $"Speed_Approach = {limits.SpeedApproach01MmMin}  (0.01 mm/min)\n" +
            $"Z_Down = {limits.ZDown01Um}  (0.1 µm)\n" +
            $"Z_Safe = {limits.ZSafe01Um}  (0.1 µm)\n" +
            $"Calibration: offX={calibration.OffsetXmm} offY={calibration.OffsetYmm} deg={calibration.ThetaOffsetDeg} " +
            $"mirror={calibration.MirrorX}/{calibration.MirrorY} verified by {calibration.VerifiedBy}\n\n" +
            "This writes D100..D105 and raises M1000 once. Physical motion is NOT verified from this HMI.",
            "Confirm one-shot pose publish",
            MessageBoxButton.YesNo,
            MessageBoxImage.Warning);
        if (confirm != MessageBoxResult.Yes) return;

        _mcPublishBusy = true;
        McPublishPoseButton.IsEnabled = false;
        try
        {
            var result = await Task.Run(() =>
                new Mc3eGantryPoseSink(client).Publish(pose, limits));

            if (result.Accepted)
            {
                SetMcMessage(
                    "POSE ENQUEUED: wrote D100..D105 and pulsed M1000. " +
                    "M1001/M103/M104 results are shown by the 1 s status poll. " +
                    "Physical motion was NOT verified from this HMI.", error: false);
            }
            else
            {
                string code = result.PlcErrorCode is ushort c ? $" (D120={c})" : string.Empty;
                SetMcMessage("POSE REJECTED: " + result.Detail + code, error: true);
            }
        }
        catch (Exception ex)
        {
            SetMcMessage("POSE FAILED: " + ex.Message, error: true);
        }
        finally
        {
            _mcPublishBusy = false;
            UpdateMcPublishEnabled();
        }
    }

    private void UpdateMcPublishEnabled()
    {
        bool connected = _mcClient?.IsConnected == true;
        bool ready = connected && TryValidatePublishInputs(out _);
        McPublishPoseButton.IsEnabled = _mcPoseArmed && ready;
        McResetErrorButton.IsEnabled = connected && _dashMcStatus is { Error: true };
    }

    private async void McResetError_Click(object sender, RoutedEventArgs e)
    {
        if (_dashMcStatus is not { Error: true })
        {
            SetMcMessage("Reset refused: M104 is not latched.", error: true);
            return;
        }
        var client = _mcClient;
        if (client is null || !client.IsConnected)
        {
            SetMcMessage("Reset refused: MC is not connected.", error: true);
            return;
        }
        var confirm = MessageBox.Show(
            "Pulse M105 to clear the latched PLC software error (M104)?\n\n" +
            "This is a software reset, NOT an emergency stop. Verify the machine is safe " +
            "and the cause is understood before resetting.",
            "Confirm M105 software reset",
            MessageBoxButton.YesNo,
            MessageBoxImage.Warning);
        if (confirm != MessageBoxResult.Yes) return;

        McResetErrorButton.IsEnabled = false;
        try
        {
            var result = await Task.Run(() => new Mc3eGantryPoseSink(client).ResetError());
            SetMcMessage(result.Detail, error: !result.Accepted);
            await RefreshMcStatusAsync();
        }
        catch (Exception ex)
        {
            SetMcMessage("Reset failed: " + ex.Message, error: true);
        }
        finally
        {
            UpdateMcPublishEnabled();
        }
    }

    private bool TryReadCalibration(out GantryCalibration? calibration, out string error)
    {
        calibration = null;
        error = string.Empty;
        if (!double.TryParse(McCalOffXBox.Text.Trim(), NumberStyles.Float, CultureInfo.InvariantCulture, out double offX)
            || !double.TryParse(McCalOffYBox.Text.Trim(), NumberStyles.Float, CultureInfo.InvariantCulture, out double offY)
            || !double.TryParse(McCalThetaBox.Text.Trim(), NumberStyles.Float, CultureInfo.InvariantCulture, out double theta))
        {
            error = "calibration offsets are empty or invalid (mm, mm, deg).";
            return false;
        }
        string verifiedBy = McCalVerifiedByBox.Text.Trim();
        if (string.IsNullOrWhiteSpace(verifiedBy))
        {
            error = "calibration needs the name of the person who verified it.";
            return false;
        }
        if (McCalVerifyCheck.IsChecked != true)
        {
            error = "calibration is not marked verified (conveyor→machine not measured).";
            return false;
        }
        calibration = new GantryCalibration(
            offX,
            offY,
            theta,
            McCalMirrorXCheck.IsChecked == true,
            McCalMirrorYCheck.IsChecked == true,
            verifiedBy,
            DateTime.UtcNow);
        return true;
    }

    private bool TryReadEndpoint(out string host, out int port, out string error)
    {
        host = McIpBox.Text.Trim();
        port = 0;
        error = string.Empty;
        if (string.IsNullOrWhiteSpace(host))
        {
            error = "IP address is empty.";
            return false;
        }
        if (!int.TryParse(McPortBox.Text.Trim(), NumberStyles.Integer, CultureInfo.InvariantCulture, out port)
            || port <= 0 || port > 65535)
        {
            error = "port must be an integer in 1..65535.";
            return false;
        }
        return true;
    }

    private bool TryParseLimits(out GantryProcessLimits limits, out string error)
    {
        limits = new GantryProcessLimits(0, 0, 0);
        error = string.Empty;
        if (!int.TryParse(McSpeedBox.Text.Trim(), NumberStyles.Integer, CultureInfo.InvariantCulture, out int speed)
            || speed <= 0)
        {
            error = "Speed_Approach must be a positive integer (0.01 mm/min).";
            return false;
        }
        if (!int.TryParse(McZDownBox.Text.Trim(), NumberStyles.Integer, CultureInfo.InvariantCulture, out int zDown)
            || zDown < 0)
        {
            error = "Z_Down must be a non-negative integer (0.1 µm).";
            return false;
        }
        if (!int.TryParse(McZSafeBox.Text.Trim(), NumberStyles.Integer, CultureInfo.InvariantCulture, out int zSafe)
            || zSafe < 0)
        {
            error = "Z_Safe must be a non-negative integer (0.1 µm).";
            return false;
        }
        limits = new GantryProcessLimits(speed, zDown, zSafe);
        return true;
    }

    private void StartMcPollTimer()
    {
        if (_mcPollTimer is null)
        {
            _mcPollTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
            _mcPollTimer.Tick += McPollTick;
        }
        _mcPollTimer.Start();
    }

    private void DisconnectMc()
    {
        _mcPollTimer?.Stop();
        Mc3eClient? client;
        lock (_mcGate)
        {
            client = _mcClient;
            _mcClient = null;
        }
        _dashMcStatus = null;
        try { client?.Dispose(); } catch { }
        UpdateMcPublishEnabled();
    }

    private void ApplyMcStatus(GantryMcStatus s)
    {
        _dashMcStatus = s;
        UpdateMcPublishEnabled();
        string endpoint = McIpBox.Text.Trim() + ":" + McPortBox.Text.Trim();
        string state = s.Error ? "ERROR (M104)"
            : s.Busy ? "BUSY (M102)"
            : s.Done ? "DONE (M1001)"
            : "IDLE";

        SetMcMessage(
            $"MC ONLINE — {endpoint} | M141 full={Bit(s.QueueFull)} M142 empty={Bit(s.QueueEmpty)} " +
            $"M146 rejected={Bit(s.EnqueueRejected)} slots D276={s.QueueSlots} mirror D202={s.QueueMirror} " +
            $"overflow D277={s.QueueOverflow} | " +
            $"M102={Bit(s.Busy)} M103={Bit(s.AtPosition)} M104={Bit(s.Error)} " +
            $"M1001={Bit(s.Done)} M105={Bit(s.ResetPulse)} | Xtarget={s.XTarget01Um} (0.1 µm) | " +
            $"vertex={s.Vertex}/4 | D120={s.ErrorCode} | D200={s.FsmStep}",
            error: s.Error || s.EnqueueRejected || s.QueueOverflow != 0);

        DashGantryPlc.Text = $"Mitsubishi MC 3E: ONLINE ({endpoint})";
        DashGantryState.Text = "Gantry: " + state;
        DashGantryVertex.Text = $"Vertex {s.Vertex}/4 · X target {s.XTarget01Um / 10000.0:F4} mm";
        DashGantryStats.Text = $"D120={s.ErrorCode} · FSM D200={s.FsmStep} · M102/M103/M104/M1001/M105 = " +
            $"{Bit(s.Busy)}/{Bit(s.AtPosition)}/{Bit(s.Error)}/{Bit(s.Done)}/{Bit(s.ResetPulse)}";

        CellGantryQuality.Text = s.Error ? "GANTRY: ERROR (M104)"
            : s.Busy ? "GANTRY: BUSY"
            : s.Done ? "GANTRY: DONE"
            : "GANTRY: IDLE";
        CellGantryLink.Text = $"MC 3E: ONLINE ({endpoint})";
        CellGantryCycle.Text = $"FSM step D200 = {s.FsmStep} · vertex {s.Vertex}/4";
        CellGantryQueue.Text = $"Queue M141/M142={Bit(s.QueueFull)}/{Bit(s.QueueEmpty)} · slots D276={s.QueueSlots} · overflow D277={s.QueueOverflow} · D120={s.ErrorCode}";
        CellGantryVision.Text = "Camera 1: " +
            (_directHik?.IsOpen == true || _sessions.Count > 0 ? "LIVE"
                : _video != null ? "VIDEO TEST" : "DISCONNECTED");
    }

    private void SetMcOffline(string message)
    {
        SetMcMessage("MC NOT CONNECTED: " + message, error: true);
        DashGantryPlc.Text = "MC 3E: NOT CONNECTED";
        DashGantryState.Text = "GANTRY: NOT CONNECTED — no live telemetry";
        DashGantryVertex.Text = "Current vertex: — / 4";
        DashGantryStats.Text = "MC NOT CONNECTED — no live telemetry";
        CellGantryQuality.Text = "GANTRY: NOT CONNECTED";
        CellGantryLink.Text = "MC 3E: NOT CONNECTED";
        CellGantryCycle.Text = "GANTRY: NOT CONNECTED";
        CellGantryQueue.Text = "GANTRY: NOT CONNECTED";
    }

    private void SetMcMessage(string message, bool error)
    {
        McStatusText.Text = message;
        McStatusText.Foreground = DashBrush(error ? "#FF978C" : "#3E8E62");
    }

    private static string Bit(bool value) => value ? "1" : "0";
}
