using System;

namespace PlateVision50.Vision;

/// <summary>
/// Vision pose in the Gantry MC input block (D100..D104) native units:
/// Xc/Yc are 0.1 µm, Theta is 0.01° CCW, already in the MACHINE frame.
/// </summary>
public sealed record GantryPose(int Xc01Um, int Yc01Um, int Theta001Deg);

/// <summary>
/// Measured conveyor-frame → machine-frame transform for the Gantry.
/// Publish is blocked until an operator enters and verifies one; there is no
/// default identity transform, because an unmeasured identity would silently
/// place the robot at the wrong coordinates.
/// </summary>
public sealed record GantryCalibration(
    double OffsetXmm,
    double OffsetYmm,
    double ThetaOffsetDeg,
    bool MirrorX,
    bool MirrorY,
    string VerifiedBy,
    DateTime VerifiedUtc)
{
    public bool IsVerified =>
        !string.IsNullOrWhiteSpace(VerifiedBy) && VerifiedUtc != default;
}

/// <summary></summary>
/// <remarks>
/// Speed_Approach is 0.01 mm/min; the upper bound is the PLC Track_Queue
/// first-scan default (3,000,000) used as the documented process ceiling.
/// Z_Down must be at least Z_Safe (values are 0.1 µm, larger = deeper; Z_Safe=0 = fully retracted).
/// </remarks>
public sealed record GantryProcessLimits(int SpeedApproach01MmMin, int ZDown01Um, int ZSafe01Um)
{
    public const int MaxSpeedApproach01MmMin = 3_000_000;

    public static bool TryCreate(int speedApproach01MmMin, int zDown01Um, int zSafe01Um,
        out GantryProcessLimits? limits, out string error)
    {
        limits = null;
        error = string.Empty;
        if (speedApproach01MmMin <= 0 || speedApproach01MmMin > MaxSpeedApproach01MmMin)
        {
            error = $"Speed_Approach must be 1..{MaxSpeedApproach01MmMin} (0.01 mm/min); got {speedApproach01MmMin}.";
            return false;
        }
        if (zDown01Um < 0)
        {
            error = "Z_Down must be non-negative (0.1 µm).";
            return false;
        }
        if (zSafe01Um < 0)
        {
            error = "Z_Safe must be non-negative (0.1 µm).";
            return false;
        }
        if (zDown01Um < zSafe01Um)
        {
            error = "Z_Down must not be shallower than Z_Safe (0.1 µm, larger = deeper).";
            return false;
        }
        limits = new GantryProcessLimits(speedApproach01MmMin, zDown01Um, zSafe01Um);
        return true;
    }
}

/// <summary>Per-queue-slot process values; all zero means keep the PLC default.</summary>
public sealed record GantrySlotProcess(int SpeedApproach01MmMin, int ZDown01Um, int ZSafe01Um)
{
    public bool HasOwnValues => SpeedApproach01MmMin != 0 || ZDown01Um != 0 || ZSafe01Um != 0;
    public static GantrySlotProcess KeepDefault { get; } = new(0, 0, 0);
}

/// <summary>Result of a pose publish or error reset attempt.</summary>
public sealed record GantryPoseResult(bool Accepted, string Detail, ushort? PlcErrorCode = null);

/// <summary>
/// Writes one pose snapshot to the Gantry PLC queue and pulses M1000 (enqueue).
/// Implementations MUST fail closed and MUST NOT report success unless the MC
/// write acknowledgement and the M1000 pulse both completed.
/// </summary>
public interface IGantryPoseSink
{
    GantryPoseResult Publish(GantryPose pose, GantryProcessLimits limits, TimeSpan? completionTimeout = null);

    /// <summary>Writes the per-slot process table with the pose and enqueues it.</summary>
    GantryPoseResult PublishWithSlotProcess(GantryPose pose, GantryProcessLimits limits,
        System.Collections.Generic.IReadOnlyList<GantrySlotProcess> slotProcess,
        TimeSpan? completionTimeout = null);

    /// <summary>Explicit operator reset: pulse M105 only when M104 is latched.</summary>
    GantryPoseResult ResetError();
}

/// <summary>
/// Converts conveyor-frame millimetres to the MC block integer units through a
/// verified calibration. Rounding is explicit: <see cref="MidpointRounding.AwayFromZero"/>.
/// </summary>
public static class GantryPoseMapping
{
    public const double UmPerMm = 10000.0;
    public const double HundredthDegPerDeg = 100.0;
    public const int MaxTheta001Deg = 4500;

    /// <summary>Conveyor frame (mm, deg) → machine frame → D100..D104 units.</summary>
    public static GantryPose FromBelt(GantryCalibration? calibration, double xMm, double yMm, double thetaDeg)
    {
        if (calibration is null || !calibration.IsVerified)
            throw new InvalidOperationException(
                "A verified conveyor→machine calibration is required before publishing a pose.");
        if (!double.IsFinite(xMm))
            throw new ArgumentOutOfRangeException(nameof(xMm), xMm, "X must be finite");
        if (!double.IsFinite(yMm))
            throw new ArgumentOutOfRangeException(nameof(yMm), yMm, "Y must be finite");
        if (!double.IsFinite(thetaDeg))
            throw new ArgumentOutOfRangeException(nameof(thetaDeg), thetaDeg, "Theta must be finite");
        if (!double.IsFinite(calibration.OffsetXmm) || !double.IsFinite(calibration.OffsetYmm)
            || !double.IsFinite(calibration.ThetaOffsetDeg))
            throw new InvalidOperationException("Calibration offsets must be finite.");

        double x = calibration.MirrorX ? -xMm : xMm;
        double y = calibration.MirrorY ? -yMm : yMm;

        double rad = calibration.ThetaOffsetDeg * Math.PI / 180.0;
        double cos = Math.Cos(rad), sin = Math.Sin(rad);
        double xMachine = x * cos - y * sin + calibration.OffsetXmm;
        double yMachine = x * sin + y * cos + calibration.OffsetYmm;

        if (Math.Abs(thetaDeg) > 45.0)
            throw new ArgumentOutOfRangeException(nameof(thetaDeg), thetaDeg, "Theta must be within -45.00..45.00 degrees");

        double thetaMachine = thetaDeg + calibration.ThetaOffsetDeg;
        if (thetaMachine > 45.0 || thetaMachine < -45.0)
        {
            thetaMachine %= 90;
            if (thetaMachine > 45.0) thetaMachine -= 90;
            else if (thetaMachine < -45.0) thetaMachine += 90;
        }

        double thetaHundredths = Math.Round(thetaMachine * HundredthDegPerDeg, MidpointRounding.AwayFromZero);
        if (Math.Abs(thetaHundredths) > MaxTheta001Deg)
            throw new ArgumentOutOfRangeException(nameof(thetaDeg), thetaDeg, "Theta must be within -45.00..45.00 degrees");

        double xc = Math.Round(xMachine * UmPerMm, MidpointRounding.AwayFromZero);
        double yc = Math.Round(yMachine * UmPerMm, MidpointRounding.AwayFromZero);
        if (xc < int.MinValue || xc > int.MaxValue)
            throw new ArgumentOutOfRangeException(nameof(xMm), xMm, "X is outside the int32 0.1 µm range");
        if (yc < int.MinValue || yc > int.MaxValue)
            throw new ArgumentOutOfRangeException(nameof(yMm), yMm, "Y is outside the int32 0.1 µm range");

        return new GantryPose((int)xc, (int)yc, (int)thetaHundredths);
    }
}
