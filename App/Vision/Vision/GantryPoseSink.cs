using System;
using System.Diagnostics;
using System.Threading;
using PlateVision50.Mc;

namespace PlateVision50.Vision;

/// <summary>
/// Gantry pose sink for the Mitsubishi Q-series MC 3E bus.
/// Writes the vision input block D100..D111, raises M1000, waits for M1001
/// (done) or M104 (error), then always releases M1000. M105 is never pulsed
/// automatically; <see cref="ResetError"/> is the explicit operator reset.
/// </summary>
public sealed class Mc3eGantryPoseSink : IGantryPoseSink
{
    public const ushort PoseWordHead = 100;     // D100..D111
    public const int PoseWordCount = 12;
    public const ushort StartBitHead = 1000;    // M1000 Cmd_Start
    public const ushort DoneBitHead = 1001;     // M1001 Tracking done
    public const ushort BusyBitHead = 102;      // M102, M103, M104, M105
    public const ushort ErrorBitHead = 104;     // M104
    public const ushort ResetBitHead = 105;     // M105 software reset
    public const ushort ErrorCodeWordHead = 120; // D120

    static readonly TimeSpan DefaultPollInterval = TimeSpan.FromMilliseconds(100);
    static readonly TimeSpan DefaultCompletionTimeout = TimeSpan.FromSeconds(15);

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
            var flags = _bus.ReadBits(BusyBitHead, 4); // M102,M103,M104,M105
            bool busy = flags[0];
            bool error = flags[2];

            var doneNow = _bus.ReadBits(DoneBitHead, 1);
            if (busy)
                return new GantryPoseResult(false, "Refused: PLC reports busy (M102 set).");
            if (doneNow[0])
                return new GantryPoseResult(false, "Refused: M1001 is still set from a previous cycle.");
            if (error)
            {
                ushort code = ReadErrorCode();
                return new GantryPoseResult(false, $"Refused: PLC error latched (M104 set, D120={code}).", code);
            }

            var words = BuildPoseWords(pose, limits);

            string? releaseFailure = null;
            GantryPoseResult result;
            try
            {
                _bus.WriteWords(PoseWordHead, words);
                _bus.WriteBits(StartBitHead, new[] { true });

                var timeout = completionTimeout ?? DefaultCompletionTimeout;
                var watch = Stopwatch.StartNew();
                while (true)
                {
                    var poll = _bus.ReadBits(BusyBitHead, 3); // M102,M103,M104
                    var done = _bus.ReadBits(DoneBitHead, 1);
                    if (poll[2])
                    {
                        ushort code = ReadErrorCode();
                        result = new GantryPoseResult(false,
                            $"PLC error during cycle (M104 set, D120={code}).", code);
                        break;
                    }
                    if (done[0])
                    {
                        result = new GantryPoseResult(true,
                            "PLC acknowledged the pose (M1001 set).");
                        break;
                    }
                    if (watch.Elapsed >= timeout)
                    {
                        result = new GantryPoseResult(false,
                            $"Timed out after {timeout.TotalSeconds:0.###} s waiting for M1001/M104.");
                        break;
                    }
                    Thread.Sleep(_pollInterval);
                }
            }
            catch (Exception ex)
            {
                result = new GantryPoseResult(false, "MC/PLC failure: " + ex.Message);
            }
            finally
            {
                // Fail closed: always try to drop the start bit, even after a failure.
                try
                {
                    _bus.WriteBits(StartBitHead, new[] { false });
                }
                catch (Exception ex)
                {
                    releaseFailure = ex.Message;
                }
            }

            if (releaseFailure is not null)
                return new GantryPoseResult(false,
                    result.Detail + " | M1000 RELEASE UNCONFIRMED: " + releaseFailure,
                    result.PlcErrorCode);
            return result;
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
