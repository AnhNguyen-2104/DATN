using System;

namespace PlateVision50.Vision;

/// <summary>
/// Vision pose in the Gantry MC input block (D100..D104) native units:
/// Xc/Yc are 0.1 µm, Theta is 0.01° CCW.
/// </summary>
public sealed record GantryPose(int Xc01Um, int Yc01Um, int Theta001Deg);

/// <summary>Commissioning process limits (D106..D111).</summary>
public sealed record GantryProcessLimits(int SpeedApproach01MmMin, int ZDown01Um, int ZSafe01Um);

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

    /// <summary>Explicit operator reset: pulse M105 only when M104 is latched.</summary>
    GantryPoseResult ResetError();
}

/// <summary>
/// Converts conveyor-frame millimetres to the MC block integer units.
/// Rounding is explicit: <see cref="MidpointRounding.AwayFromZero"/>.
/// </summary>
public static class GantryPoseMapping
{
    public const double UmPerMm = 10000.0;
    public const double HundredthDegPerDeg = 100.0;
    public const int MaxTheta001Deg = 4500;

    public static GantryPose FromBelt(double xMm, double yMm, double thetaDeg)
    {
        if (!double.IsFinite(xMm))
            throw new ArgumentOutOfRangeException(nameof(xMm), xMm, "X must be finite");
        if (!double.IsFinite(yMm))
            throw new ArgumentOutOfRangeException(nameof(yMm), yMm, "Y must be finite");
        if (!double.IsFinite(thetaDeg))
            throw new ArgumentOutOfRangeException(nameof(thetaDeg), thetaDeg, "Theta must be finite");

        double thetaHundredths = Math.Round(thetaDeg * HundredthDegPerDeg, MidpointRounding.AwayFromZero);
        if (Math.Abs(thetaHundredths) > MaxTheta001Deg)
            throw new ArgumentOutOfRangeException(nameof(thetaDeg), thetaDeg, "Theta must be within -45.00..45.00 degrees");

        double xc = Math.Round(xMm * UmPerMm, MidpointRounding.AwayFromZero);
        double yc = Math.Round(yMm * UmPerMm, MidpointRounding.AwayFromZero);
        if (xc < int.MinValue || xc > int.MaxValue)
            throw new ArgumentOutOfRangeException(nameof(xMm), xMm, "X is outside the int32 0.1 µm range");
        if (yc < int.MinValue || yc > int.MaxValue)
            throw new ArgumentOutOfRangeException(nameof(yMm), yMm, "Y is outside the int32 0.1 µm range");

        return new GantryPose((int)xc, (int)yc, (int)thetaHundredths);
    }
}
