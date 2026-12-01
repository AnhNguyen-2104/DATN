using System;
using System.Globalization;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using PlateVision50.Vision;

namespace PlateVision50;

public partial class MovingPickWindow : Window
{
    private MovingPickConfig _loadedConfig;
    private MovingPickConfig? _validatedConfig;
    private MovingPickCoordinator _coordinator;

    public MovingPickWindow()
    {
        InitializeComponent();
        _loadedConfig = MovingPickConfig.Load();
        _coordinator = new MovingPickCoordinator(_loadedConfig);
        LoadFields(_loadedConfig);
        RefreshTrayStatus();
        SetAction("Loaded " + MovingPickConfig.DefaultPath + ". Runtime authorization remains NOT GRANTED.");
    }

    private void LoadFields(MovingPickConfig config)
    {
        TrayRows.Text = config.Tray.Rows.ToString(CultureInfo.InvariantCulture);
        TrayCols.Text = config.Tray.Columns.ToString(CultureInfo.InvariantCulture);
        OriginX.Text = config.Tray.OriginXmm.ToString("R", CultureInfo.InvariantCulture);
        OriginY.Text = config.Tray.OriginYmm.ToString("R", CultureInfo.InvariantCulture);
        PitchX.Text = config.Tray.PitchXmm.ToString("R", CultureInfo.InvariantCulture);
        PitchY.Text = config.Tray.PitchYmm.ToString("R", CultureInfo.InvariantCulture);
        TrayAngle.Text = config.Tray.AngleDeg.ToString("R", CultureInfo.InvariantCulture);
        MaxPoseAge.Text = config.MaxPoseAgeMs.ToString(CultureInfo.InvariantCulture);
        MaxEncoderAge.Text = config.MaxEncoderAgeMs.ToString(CultureInfo.InvariantCulture);
        OffsetX.Text = config.Tunables.OffsetXmm.ToString("R", CultureInfo.InvariantCulture);
        OffsetY.Text = config.Tunables.OffsetYmm.ToString("R", CultureInfo.InvariantCulture);
        ThetaOffset.Text = config.Tunables.ThetaOffsetDeg.ToString("R", CultureInfo.InvariantCulture);
        InvertSignX.IsChecked = config.Tunables.InvertSignX;
        InvertSignY.IsChecked = config.Tunables.InvertSignY;
        PlaceHeight.Text = config.Tunables.PlaceHeightMm.ToString("R", CultureInfo.InvariantCulture);
        ApproachSpeed.Text = config.Tunables.ApproachSpeedMmS.ToString("R", CultureInfo.InvariantCulture);
        CommandTimeout.Text = config.Tunables.CommandTimeoutMs.ToString(CultureInfo.InvariantCulture);
    }

    private void Validate_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            if (!TryBuildConfig(out MovingPickConfig? config, out string error))
            {
                SetAction("INVALID: " + error);
                return;
            }
            _validatedConfig = config;
            _coordinator = new MovingPickCoordinator(config!);
            RefreshTrayStatus();
            SetAction("VALID: config parsed. Calibration remains NOT VERIFIED; runtime authorization remains NOT GRANTED.");
        }
        catch (Exception ex)
        {
            SetAction("VALIDATE ERROR: " + ex.Message);
        }
    }

    private void SaveConfig_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            if (!TryBuildConfig(out MovingPickConfig? config, out string error))
            {
                SetAction("SAVE REFUSED: " + error);
                return;
            }
            if (!config!.TrySave(out error))
            {
                SetAction("SAVE FAILED: " + error);
                return;
            }
            _loadedConfig = config;
            SetAction("SAVED: " + MovingPickConfig.DefaultPath + " (correlation and calibration values preserved from Load).");
        }
        catch (Exception ex)
        {
            SetAction("SAVE ERROR: " + ex.Message);
        }
    }

    private void Reload_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            _loadedConfig = MovingPickConfig.Load();
            _coordinator = new MovingPickCoordinator(_loadedConfig);
            _validatedConfig = null;
            LoadFields(_loadedConfig);
            RefreshTrayStatus();
            SetAction("RELOADED: " + MovingPickConfig.DefaultPath + ". Calibration remains NOT VERIFIED.");
        }
        catch (Exception ex)
        {
            SetAction("RELOAD ERROR: " + ex.Message);
        }
    }

    private void PreviewJob_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            if (_validatedConfig is null)
            {
                SetAction("PREVIEW REFUSED: press VALIDATE first; a valid parsed config is required.");
                return;
            }
            if (!TryBuildConfig(out MovingPickConfig? current, out string error))
            {
                SetAction("PREVIEW REFUSED: " + error);
                return;
            }
            if (!Equals(current, _validatedConfig))
            {
                SetAction("PREVIEW REFUSED: fields changed since VALIDATE; press VALIDATE again.");
                return;
            }

            long now = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
            var request = new MovingPickRequest(
                Sequence: 1,
                PickXmm: 100,
                PickYmm: 50,
                PickThetaDeg: 0,
                ProductId: 1,
                SourceTrackKey: 7,
                EncoderCountAtCapture: 1000,
                CapturedUnixMs: now);
            var sample = new ConveyorSample(
                EncoderCount: 1000,
                Speed01MmS: 800,
                Qd62Ready: true,
                Qd62Fault: false,
                VirtualMode: true,
                SampledUnixMs: now);

            var previewCoordinator = new MovingPickCoordinator(_validatedConfig) { Armed = true };
            MovingPickResult result = previewCoordinator.Prepare(request, now, sample, runtimeAuthorized: true);
            string gate = result.Accepted ? "GATE: accepted" : "GATE: " + result.Reason;
            _validatedConfig.Tray.TrySlotAt(0, out TraySlot slot);
            string layout = "layout unavailable";
            if (PickContract.TryCreate(
                    PickContract.VersionCurrent, 1, 1, 7, 1000, now, 0,
                    request.PickXmm, request.PickYmm, request.PickThetaDeg,
                    0, slot.PlaceXmm, slot.PlaceYmm, slot.PlaceThetaDeg,
                    PickJobFlags.Fresh, PickJobLimits.Default,
                    out PickJob? layoutJob, out _)
                && layoutJob is not null)
            {
                layout = "LAYOUT-ONLY words (" + PickContract.WordCount + "): " +
                    string.Join(" ", PickContract.ToWords(layoutJob)
                        .Select(w => w.ToString("X4", CultureInfo.InvariantCulture)));
            }
            SetAction("OFFLINE PREVIEW — NOT SENT. " + gate + " — " + result.Message + "\n" + layout);
        }
        catch (Exception ex)
        {
            SetAction("PREVIEW ERROR: " + ex.Message);
        }
    }

    private void TrayReset_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            bool conveyorIdle = ConveyorIdleCheck.IsChecked == true;
            bool pickIdle = PickIdleCheck.IsChecked == true;
            if (!conveyorIdle || !pickIdle)
            {
                SetAction("TRAY RESET REFUSED: both operator idle statements must be confirmed.");
                return;
            }

            MessageBoxResult answer = MessageBox.Show(
                this,
                "Reset tray counters and increment the epoch?\n\nThis uses only the operator's asserted idle state; no sensor or PLC state is read.",
                "TRAY RESET (GATED)",
                MessageBoxButton.YesNo,
                MessageBoxImage.Warning);
            if (answer != MessageBoxResult.Yes)
            {
                SetAction("TRAY RESET cancelled by operator.");
                return;
            }

            bool ok = _coordinator.TryResetTray(conveyorIdle, pickIdle, out string reason);
            RefreshTrayStatus();
            SetAction(ok
                ? "TRAY RESET OK: epoch " + _coordinator.Tray.ResetEpoch.ToString(CultureInfo.InvariantCulture) + "."
                : "TRAY RESET REFUSED: " + reason);
        }
        catch (Exception ex)
        {
            SetAction("TRAY RESET ERROR: " + ex.Message);
        }
    }

    private bool TryBuildConfig(out MovingPickConfig? config, out string error)
    {
        config = null;
        if (!TryReadInt(TrayRows, "tray rows", out int rows, out error)) return false;
        if (!TryReadInt(TrayCols, "tray columns", out int cols, out error)) return false;
        if (!TryReadDouble(OriginX, "origin X", out double originX, out error)) return false;
        if (!TryReadDouble(OriginY, "origin Y", out double originY, out error)) return false;
        if (!TryReadDouble(PitchX, "pitch X", out double pitchX, out error)) return false;
        if (!TryReadDouble(PitchY, "pitch Y", out double pitchY, out error)) return false;
        if (!TryReadDouble(TrayAngle, "tray angle", out double angle, out error)) return false;
        if (!TryReadInt(MaxPoseAge, "max pose age", out int maxPoseAge, out error)) return false;
        if (!TryReadInt(MaxEncoderAge, "max encoder age", out int maxEncoderAge, out error)) return false;
        if (!TryReadDouble(OffsetX, "offset X", out double offsetX, out error)) return false;
        if (!TryReadDouble(OffsetY, "offset Y", out double offsetY, out error)) return false;
        if (!TryReadDouble(ThetaOffset, "theta offset", out double thetaOffset, out error)) return false;
        if (!TryReadDouble(PlaceHeight, "place height", out double placeHeight, out error)) return false;
        if (!TryReadDouble(ApproachSpeed, "approach speed", out double approachSpeed, out error)) return false;
        if (!TryReadInt(CommandTimeout, "command timeout", out int commandTimeout, out error)) return false;

        if (!MovingPickTunables.TryCreate(
                offsetX,
                offsetY,
                thetaOffset,
                InvertSignX.IsChecked == true,
                InvertSignY.IsChecked == true,
                placeHeight,
                approachSpeed,
                commandTimeout,
                out MovingPickTunables? tunables,
                out error))
        {
            return false;
        }

        return MovingPickConfig.TryCreate(
            maxPoseAge,
            maxEncoderAge,
            rows,
            cols,
            originX,
            originY,
            pitchX,
            pitchY,
            angle,
            tunables!,
            _loadedConfig.CorrelationVerified,
            _loadedConfig.CalibratedBy,
            _loadedConfig.CalibratedUtc,
            out config,
            out error);
    }

    private static bool TryReadDouble(TextBox box, string label, out double value, out string error)
    {
        value = 0;
        error = string.Empty;
        try
        {
            if (!double.TryParse(
                    (box.Text ?? string.Empty).Trim(),
                    NumberStyles.Float | NumberStyles.AllowThousands,
                    CultureInfo.InvariantCulture,
                    out value))
            {
                error = $"{label} must be a number using invariant culture; got '{box.Text}'.";
                return false;
            }
            return true;
        }
        catch (Exception ex)
        {
            error = $"{label} parse failed: {ex.Message}";
            return false;
        }
    }

    private static bool TryReadInt(TextBox box, string label, out int value, out string error)
    {
        value = 0;
        error = string.Empty;
        try
        {
            if (!int.TryParse(
                    (box.Text ?? string.Empty).Trim(),
                    NumberStyles.Integer,
                    CultureInfo.InvariantCulture,
                    out value))
            {
                error = $"{label} must be an integer using invariant culture; got '{box.Text}'.";
                return false;
            }
            return true;
        }
        catch (Exception ex)
        {
            error = $"{label} parse failed: {ex.Message}";
            return false;
        }
    }

    private void RefreshTrayStatus()
    {
        ZigZagTrayAllocator tray = _coordinator.Tray;
        int free = tray.Capacity - tray.ReservedCount - tray.OccupiedCount;
        TrayCountsText.Text = "Tray free: " + free.ToString(CultureInfo.InvariantCulture)
            + " | reserved: " + tray.ReservedCount.ToString(CultureInfo.InvariantCulture)
            + " | occupied: " + tray.OccupiedCount.ToString(CultureInfo.InvariantCulture)
            + " | capacity: " + tray.Capacity.ToString(CultureInfo.InvariantCulture);
        EpochText.Text = "Epoch: " + tray.ResetEpoch.ToString(CultureInfo.InvariantCulture);
    }

    private void SetAction(string message) => ActionText.Text = message;
}
