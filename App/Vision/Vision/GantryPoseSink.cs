using System;
using System.Diagnostics;
using System.Threading;
using PlateVision50.Mc;

namespace PlateVision50.Vision;

/// <summary>
/// Gantry pose sink for the Mitsubishi Q-series MC 3E bus.
/// Writes the vision input block D100..D111, pulses M1000 (enqueue), and reads
/// M1001/M103/M104 for the result. M1000 is a pulse, not a hold: it is always
/// released after at least one PLC scan, independently of M1001.
/// M105 is never pulsed automatically; <see cref="ResetError"/> is the explicit
/// operator reset.
/// </summary>
public sealed class Mc3eGantryPoseSink : IGantryPoseSink
{
    public const ushort PoseWordHead = 100;      // D100..D111
    public const int PoseWordCount = 12;
    public const ushort StartBitHead = 1000;     // M1000 enqueue pulse
    public const ushort DoneBitHead = 1001;      // M1001 done pulse (one job)
    public const ushort AtPositionBitHead = 103; // M103 at position
    public const ushort ErrorBitHead = 104;      // M104 error
    public const ushort ResetBitHead = 105;      // M105 software reset
    public const ushort QueueFullBitHead = 141;  // M141 queue full
    public const ushort QueueEmptyBitHead = 142;// M142 queue empty
    public const ushort ErrorCodeWordHead = 120; // D120 software error code

    static readonly TimeSpan DefaultPollInterval = TimeSpan.FromMilliseconds(100);
    static readonly TimeSpan DefaultObserveWindow = TimeSpan.FromMilliseconds(500);
    static readonly TimeSpan PulseHold = TimeSpan.FromMilliseconds(150);

    readonly IGantryPlcBus _bus;
    readonly TimeSpan _pollInterval;

    public Mc3eGantryPoseSink(IGantryPlcBus bus, TimeSpan? pollInterval = null)
    {
        _bus = bus ?? throw new ArgumentNullException(nameof(bus));
        _pollInterval = pollInterval ?? DefaultPollInterval;
        if (_pollInterval <= TimeSpan.Zero)
            throw new ArgumentOutOfRangeException(nameof(pollInterval), pollInterval, "Poll interval must be positive");
    }

    public GantryPoseResult Publish(GantryPose pose, GantryProcessLimits limits, TimeSpan? completionTimeout = null)
    {
        if (pose is null) throw new ArgumentNullException(nameof(pose));
        if (limits is null) throw new ArgumentNullException(nameof(limits));

        try
        {
            var queue = _bus.ReadBits(QueueFullBitHead, 2); // M141 full, M142 empty
            if (queue[0])
                return new GantryPoseResult(false,
                    "Refused: gantry queue is full (M141 set). No D block written.");

            var error = _bus.ReadBits(ErrorBitHead, 1);
            if (error[0])
            {
                ushort latched = ReadErrorCode();
                return new GantryPoseResult(false,
                    $"Refused: PLC error latched (M104 set, D120={latched}).", latched);
            }

            var startNow = _bus.ReadBits(StartBitHead, 1);
            if (startNow[0])
                return new GantryPoseResult(false,
                    "Refused: M1000 is already set (previous enqueue pulse not released).");

            var words = BuildPoseWords(pose, limits);

            string? writeFailure = null;
            try
            {
                _bus.WriteWords(PoseWordHead, words);
                _bus.WriteBits(StartBitHead, new[] { true });
            }
            catch (Exception ex)
            {
                writeFailure = ex.Message;
            }

            string? releaseFailure = null;
            try
            {
                if (writeFailure is null)
                    Thread.Sleep(PulseHold); // hold M1000 across at least one PLC scan
                _bus.WriteBits(StartBitHead, new[] { false });
            }
            catch (Exception ex)
            {
                releaseFailure = ex.Message;
            }

            if (writeFailure is not null)
                return new GantryPoseResult(false, "MC/PLC failure before enqueue: " + writeFailure);
            if (releaseFailure is not null)
                return new GantryPoseResult(false,
                    "M1000 PULSE RELEASE UNCONFIRMED: " + releaseFailure);

            // Enqueue is confirmed by the MC write acknowledgement + M1000 pulse.
            // M1001/M103/M104 are then observed best-effort (M1001 is a pulse and
            // can be missed by polling; the 1 s status poll reports later results).
            var observe = completionTimeout ?? DefaultObserveWindow;
            var watch = Stopwatch.StartNew();
            while (true)
            {
                var err = _bus.ReadBits(ErrorBitHead, 1);
                if (err[0])
                {
                    ushort code = ReadErrorCode();
                    return new GantryPoseResult(false,
                        $"PLC error after enqueue (M104 set, D120={code}).", code);
                }

                var done = _bus.ReadBits(DoneBitHead, 1);
                if (done[0])
                    return new GantryPoseResult(true,
                        "Enqueued: D100..D111 written, M1000 pulsed; M1001 observed.");

                if (watch.Elapsed >= observe)
                    return new GantryPoseResult(true,
                        "Enqueued: D100..D111 written, M1000 pulsed; M1001 not observed in the observe window.");

                Thread.Sleep(_pollInterval);
            }
        }
        catch (Exception ex)
        {
            return new GantryPoseResult(false, "MC/PLC failure: " + ex.Message);
        }
    }

    public GantryPoseResult ResetError()
    {
        try
        {
            var latched = _bus.ReadBits(ErrorBitHead, 1);
            if (!latched[0])
                return new GantryPoseResult(false, "No latched PLC error (M104=0); M105 was not pulsed.");

            _bus.WriteBits(ResetBitHead, new[] { true });
            // Hold M105 across at least one PLC scan before dropping it.
            Thread.Sleep(200);
            _bus.WriteBits(ResetBitHead, new[] { false });
            return new GantryPoseResult(true, "M105 pulsed to reset the PLC software error.");
        }
        catch (Exception ex)
        {
            return new GantryPoseResult(false, "Reset failed: " + ex.Message);
        }
    }

    ushort ReadErrorCode()
    {
        var word = _bus.ReadWords(ErrorCodeWordHead, 1);
        return word[0];
    }

    public static ushort[] BuildPoseWords(GantryPose pose, GantryProcessLimits limits)
    {
        if (pose is null) throw new ArgumentNullException(nameof(pose));
        if (limits is null) throw new ArgumentNullException(nameof(limits));

        return new ushort[]
        {
            (ushort)(pose.Xc01Um & 0xFFFF),
            (ushort)((uint)pose.Xc01Um >> 16),
            (ushort)(pose.Yc01Um & 0xFFFF),
            (ushort)((uint)pose.Yc01Um >> 16),
            unchecked((ushort)pose.Theta001Deg),
            0, // D105 reserved
            (ushort)(limits.SpeedApproach01MmMin & 0xFFFF),
            (ushort)((uint)limits.SpeedApproach01MmMin >> 16),
            (ushort)(limits.ZDown01Um & 0xFFFF),
            (ushort)((uint)limits.ZDown01Um >> 16),
            (ushort)(limits.ZSafe01Um & 0xFFFF),
            (ushort)((uint)limits.ZSafe01Um >> 16),
        };
    }
}
