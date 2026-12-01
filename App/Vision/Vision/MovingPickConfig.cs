using System;
using System.IO;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace PlateVision50.Vision;

/// <summary>
/// Hard runtime authorization for moving picks. Moving picks stay permanently
/// DISARMED in this milestone: this is a compile-time constant and no config,
/// UI path or serialized field can set it true. It may only change with a live
/// slot from the project master plus an on-shift operator and a passing
/// interlock / CPU-identity check, which is out of scope here.
/// </summary>
public static class PickRuntimeAuthorization
{
    public const bool Approved = false;
}

/// <summary>
/// Operator-entered tool-frame correction and motion values for a moving pick.
/// Nothing here is measured automatically; the values are diagnostic until the
/// controlling calibration is proven at the machine.
/// </summary>
public sealed record MovingPickTunables(
    double OffsetXmm,
    double OffsetYmm,
    double ThetaOffsetDeg,
    bool InvertSignX,
    bool InvertSignY,
    double PlaceHeightMm,
    double ApproachSpeedMmS,
    int CommandTimeoutMs)
{
    public static MovingPickTunables Default { get; } =
        new(0, 0, 0, false, false, 0, 50, 300);

    public const double MaxAbsOffsetMm = 1000.0;
    public const double MaxAbsThetaOffsetDeg = 45.0;
    public const double MaxPlaceHeightMm = 500.0;
    public const double MinApproachSpeedMmS = 1.0;
    public const double MaxApproachSpeedMmS = 500.0;
    public const int MinCommandTimeoutMs = 50;
    public const int MaxCommandTimeoutMs = 10000;

    public static bool TryCreate(
        double offsetXmm,
        double offsetYmm,
        double thetaOffsetDeg,
        bool invertSignX,
        bool invertSignY,
        double placeHeightMm,
        double approachSpeedMmS,
        int commandTimeoutMs,
        out MovingPickTunables? tunables,
        out string error)
    {
        tunables = null;
        error = string.Empty;

        if (!double.IsFinite(offsetXmm) || Math.Abs(offsetXmm) > MaxAbsOffsetMm)
        {
            error = $"offsetX must be finite and within ±{MaxAbsOffsetMm} mm; got {offsetXmm}.";
            return false;
        }
        if (!double.IsFinite(offsetYmm) || Math.Abs(offsetYmm) > MaxAbsOffsetMm)
        {
            error = $"offsetY must be finite and within ±{MaxAbsOffsetMm} mm; got {offsetYmm}.";
            return false;
        }
        if (!double.IsFinite(thetaOffsetDeg) || Math.Abs(thetaOffsetDeg) > MaxAbsThetaOffsetDeg)
        {
            error = $"thetaOffset must be finite and within ±{MaxAbsThetaOffsetDeg} degrees; got {thetaOffsetDeg}.";
            return false;
        }
        if (!double.IsFinite(placeHeightMm) || placeHeightMm < 0 || placeHeightMm > MaxPlaceHeightMm)
        {
            error = $"placeHeight must be finite and within 0..{MaxPlaceHeightMm} mm; got {placeHeightMm}.";
            return false;
        }
        if (!double.IsFinite(approachSpeedMmS)
            || approachSpeedMmS < MinApproachSpeedMmS
            || approachSpeedMmS > MaxApproachSpeedMmS)
        {
            error = $"approachSpeed must be finite and within {MinApproachSpeedMmS}..{MaxApproachSpeedMmS} mm/s; got {approachSpeedMmS}.";
            return false;
        }
        if (commandTimeoutMs < MinCommandTimeoutMs || commandTimeoutMs > MaxCommandTimeoutMs)
        {
            error = $"commandTimeout must be within {MinCommandTimeoutMs}..{MaxCommandTimeoutMs} ms; got {commandTimeoutMs}.";
            return false;
        }

        tunables = new MovingPickTunables(offsetXmm, offsetYmm, thetaOffsetDeg,
            invertSignX, invertSignY, placeHeightMm, approachSpeedMmS, commandTimeoutMs);
        return true;
    }
}

/// <summary>
/// Persisted moving-pick configuration: freshness limits, tray layout, tool
/// tunables and the operator calibration record. A missing, unreadable or
/// invalid file loads as <see cref="DisarmedDefault"/>; calibration is never
/// inferred from a bare JSON object.
/// </summary>
public sealed record MovingPickConfig(
    int MaxPoseAgeMs,
    int MaxEncoderAgeMs,
    TrayLayout Tray,
    MovingPickTunables Tunables,
    bool CorrelationVerified,
    string CalibratedBy,
    DateTime CalibratedUtc)
{
    public const int MinAgeMs = 50;
    public const int MaxAgeMs = 5000;

    [JsonIgnore]
    public bool IsCalibrated =>
        !string.IsNullOrWhiteSpace(CalibratedBy) && CalibratedUtc != default;

    public static MovingPickConfig DisarmedDefault { get; } = CreateDisarmedDefault();

    public static string DefaultPath =>
        Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),
            "PlateVision50",
            "moving-pick.json");

    public static bool TryCreate(
        int maxPoseAgeMs,
        int maxEncoderAgeMs,
        int trayRows,
        int trayColumns,
        double trayOriginXmm,
        double trayOriginYmm,
        double trayPitchXmm,
        double trayPitchYmm,
        double trayAngleDeg,
        MovingPickTunables tunables,
        bool correlationVerified,
        string calibratedBy,
        DateTime calibratedUtc,
        out MovingPickConfig? config,
        out string error)
    {
        config = null;
        error = string.Empty;

        if (maxPoseAgeMs < MinAgeMs || maxPoseAgeMs > MaxAgeMs)
        {
            error = $"maxPoseAgeMs must be within {MinAgeMs}..{MaxAgeMs}; got {maxPoseAgeMs}.";
            return false;
        }
        if (maxEncoderAgeMs < MinAgeMs || maxEncoderAgeMs > MaxAgeMs)
        {
            error = $"maxEncoderAgeMs must be within {MinAgeMs}..{MaxAgeMs}; got {maxEncoderAgeMs}.";
            return false;
        }
        if (!TrayLayout.TryCreate(trayRows, trayColumns, trayOriginXmm, trayOriginYmm,
                trayPitchXmm, trayPitchYmm, trayAngleDeg, out TrayLayout? tray, out error))
        {
            return false;
        }
        if (tunables is null)
        {
            error = "tunables are required.";
            return false;
        }
        if (!MovingPickTunables.TryCreate(
                tunables.OffsetXmm,
                tunables.OffsetYmm,
                tunables.ThetaOffsetDeg,
                tunables.InvertSignX,
                tunables.InvertSignY,
                tunables.PlaceHeightMm,
                tunables.ApproachSpeedMmS,
                tunables.CommandTimeoutMs,
                out MovingPickTunables? validated,
                out error))
        {
            return false;
        }

        config = new MovingPickConfig(
            maxPoseAgeMs,
            maxEncoderAgeMs,
            tray!,
            validated!,
            correlationVerified,
            calibratedBy ?? string.Empty,
            calibratedUtc);
        return true;
    }

    public static MovingPickConfig Load(string? path = null)
    {
        string resolved = string.IsNullOrWhiteSpace(path) ? DefaultPath : path!;
        try
        {
            if (!File.Exists(resolved))
            {
                return DisarmedDefault;
            }
            string json = File.ReadAllText(resolved);
            var raw = JsonSerializer.Deserialize<MovingPickConfig>(json, JsonOptions);
            if (raw is null || raw.Tray is null || raw.Tunables is null)
            {
                return DisarmedDefault;
            }
            if (!TryCreate(
                    raw.MaxPoseAgeMs,
                    raw.MaxEncoderAgeMs,
                    raw.Tray.Rows,
                    raw.Tray.Columns,
                    raw.Tray.OriginXmm,
                    raw.Tray.OriginYmm,
                    raw.Tray.PitchXmm,
                    raw.Tray.PitchYmm,
                    raw.Tray.AngleDeg,
                    raw.Tunables,
                    raw.CorrelationVerified,
                    raw.CalibratedBy,
                    raw.CalibratedUtc,
                    out MovingPickConfig? config,
                    out _))
            {
                return DisarmedDefault;
            }
            return config!;
        }
        catch (Exception)
        {
            return DisarmedDefault;
        }
    }

    public bool TrySave(out string error, string? path = null)
    {
        string resolved = string.IsNullOrWhiteSpace(path) ? DefaultPath : path!;
        error = string.Empty;
        try
        {
            string? dir = Path.GetDirectoryName(resolved);
            if (!string.IsNullOrEmpty(dir))
            {
                Directory.CreateDirectory(dir);
            }
            File.WriteAllText(resolved, JsonSerializer.Serialize(this, JsonOptions));
            return true;
        }
        catch (Exception ex)
        {
            error = "Could not save moving-pick file: " + ex.Message;
            return false;
        }
    }

    static readonly JsonSerializerOptions JsonOptions = new()
    {
        WriteIndented = true,
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase,
    };

    static MovingPickConfig CreateDisarmedDefault() => new(
        300,
        300,
        new TrayLayout(4, 8, 0, 0, 40, 40, 0),
        MovingPickTunables.Default,
        false,
        string.Empty,
        default);
}
