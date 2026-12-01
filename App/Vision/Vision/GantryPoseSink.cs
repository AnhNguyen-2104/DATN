using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using System.Threading;
using PlateVision50.Mc;

namespace PlateVision50.Vision;

/// <summary>
/// Gantry pose sink for the Mitsubishi Q-series MC 3E bus.
/// Writes D100..D105 (and D106..D111 only when the global limits changed),
/// pulses M1000 (enqueue), then confirms the enqueue by observing D276/D202
/// change. M143 is a one-scan pulse and is not used for confirmation.
/// M1000 is always released after at least one PLC scan. M105 is never pulsed
/// automatically; <see cref="ResetError"/> is the explicit operator reset.
/// </summary>
public sealed class Mc3eGantryPoseSink : IGantryPoseSink
{
    static readonly TimeSpan DefaultPollInterval = TimeSpan.FromMilliseconds(100);
    static readonly TimeSpan DefaultObserveWindow = TimeSpan.FromSeconds(2);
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

    public GantryPoseResult Publish(GantryPose pose, GantryProcessLimits limits, TimeSpan? completionTimeout = null) =>
        PublishCore(pose, limits, null, completionTimeout);

    public GantryPoseResult PublishWithSlotProcess(GantryPose pose, GantryProcessLimits limits,
        IReadOnlyList<GantrySlotProcess> slotProcess, TimeSpan? completionTimeout = null)
    {
        if (pose is null) throw new ArgumentNullException(nameof(pose));
        if (limits is null) throw new ArgumentNullException(nameof(limits));
        ValidateSlotProcess(slotProcess);
        if (slotProcess.Any(s => !s.HasOwnValues))
        {
            if (limits.SpeedApproach01MmMin <= 0)
                return new GantryPoseResult(false,
                    "Refused: slots without own values inherit the global values, but global " +
                    "Speed_Approach is 0. Configure global process values first. No D block written.");
            if (!GantryProcessLimits.TryCreate(limits.SpeedApproach01MmMin, limits.ZDown01Um,
                    limits.ZSafe01Um, out _, out string globalError))
                return new GantryPoseResult(false,
                    "Refused: per-slot fallback needs valid global values: " + globalError + " No D block written.");
        }
        return PublishCore(pose, limits, slotProcess, completionTimeout);
    }

    GantryPoseResult PublishCore(GantryPose pose, GantryProcessLimits limits,
        IReadOnlyList<GantrySlotProcess>? slotProcess, TimeSpan? completionTimeout)
    {
        if (pose is null) throw new ArgumentNullException(nameof(pose));
        if (limits is null) throw new ArgumentNullException(nameof(limits));

        if (slotProcess is null && limits.SpeedApproach01MmMin <= 0)
            return new GantryPoseResult(false,
                "Refused: global Speed_Approach is 0; with M160..M167 cleared the PLC raises 501. " +
                "Configure global process values first. No D block written.");

        try
        {
            var full = _bus.ReadBits(GantryContract.QueueFullBit, 1);
            if (full[0])
                return new GantryPoseResult(false,
                    "Refused: gantry queue is full (M141 set). No D block written.");

            var error = _bus.ReadBits(GantryContract.ErrorBit, 1);
            if (error[0])
            {
                ushort latched = ReadErrorCode();
                return new GantryPoseResult(false,
                    $"Refused: PLC error latched (M104 set, D120={latched}).", latched);
            }

            var startNow = _bus.ReadBits(GantryContract.StartPulseBit, 1);
            if (startNow[0])
                return new GantryPoseResult(false,
                    "Refused: M1000 is already set (previous enqueue pulse not released).");

            try
            {
                _bus.WriteWords(GantryContract.PoseWordHead, BuildPoseWords(pose));
                if (slotProcess is null)
                {
                    _bus.WriteBits(GantryContract.SlotProcessFlagBase,
                        new bool[GantryContract.SlotProcessFlagCount]);
                    var wanted = BuildGlobalWords(limits);
                    var current = _bus.ReadWords(GantryContract.GlobalWordHead, GantryContract.GlobalWordCount);
                    if (!SameWords(current, wanted))
                        _bus.WriteWords(GantryContract.GlobalWordHead, wanted);
                }
                else
                {
                    var table = BuildSlotProcessWords(slotProcess, limits);
                    _bus.WriteWords(GantryContract.SlotSpeedBase, table[0..16]);
                    _bus.WriteWords(GantryContract.SlotZDownBase, table[16..32]);
                    _bus.WriteWords(GantryContract.SlotZSafeBase, table[32..48]);
                    _bus.WriteBits(GantryContract.SlotProcessFlagBase, BuildSlotProcessFlags(slotProcess));
                    // PLC captures the global block at enqueue; zero it so the slot table survives.
                    _bus.WriteWords(GantryContract.GlobalWordHead, new ushort[GantryContract.GlobalWordCount]);
                }
            }
            catch (Exception ex)
            {
                return new GantryPoseResult(false, "MC/PLC failure before enqueue: " + ex.Message);
            }

            ushort tailBefore = _bus.ReadWords(GantryContract.QueueSlotsWord, 1)[0];
            ushort mirrorBefore = _bus.ReadWords(GantryContract.QueueMirrorWord, 1)[0];
            ushort overflowBefore = _bus.ReadWords(GantryContract.OverflowWord, 1)[0];

            string? releaseFailure = null;
            try
            {
                _bus.WriteBits(GantryContract.StartPulseBit, new[] { true });
                Thread.Sleep(PulseHold); // hold M1000 across at least one PLC scan
            }
            catch (Exception ex)
            {
                releaseFailure = ex.Message;
            }
            finally
            {
                try
                {
                    _bus.WriteBits(GantryContract.StartPulseBit, new[] { false });
                }
                catch (Exception ex)
                {
                    releaseFailure ??= ex.Message;
                }
            }

            if (releaseFailure is not null)
                return new GantryPoseResult(false,
                    "M1000 PULSE RELEASE UNCONFIRMED: " + releaseFailure);

            // Enqueue is confirmed only by D276/D202 changing (M143 is one scan).
            string written = slotProcess is null
                ? "D100..D105 written"
                : "D100..D105 + D340..D387 written";
            var observe = completionTimeout ?? DefaultObserveWindow;
            var watch = Stopwatch.StartNew();
            while (true)
            {
                ushort tail = _bus.ReadWords(GantryContract.QueueSlotsWord, 1)[0];
                ushort mirror = _bus.ReadWords(GantryContract.QueueMirrorWord, 1)[0];
                ushort overflow = _bus.ReadWords(GantryContract.OverflowWord, 1)[0];

                if (tail != tailBefore || mirror != mirrorBefore)
                    return new GantryPoseResult(true,
                        $"Enqueued: {written}, M1000 pulsed; D276 {tailBefore}->{tail}, " +
                        $"D202 {mirrorBefore}->{mirror}.");

                var rejected = _bus.ReadBits(GantryContract.EnqueueRejectedBit, 1);
                var stillFull = _bus.ReadBits(GantryContract.QueueFullBit, 1);
                if (overflow != overflowBefore || rejected[0] || stillFull[0])
                    return new GantryPoseResult(false,
                        $"Rejected by PLC: D277 {overflowBefore}->{overflow}, " +
                        $"M146={rejected[0]}, M141={stillFull[0]}; D276/D202 unchanged.");

                var err = _bus.ReadBits(GantryContract.ErrorBit, 1);
                if (err[0])
                {
                    ushort code = ReadErrorCode();
                    return new GantryPoseResult(false,
                        $"PLC error after enqueue (M104 set, D120={code}).", code);
                }

                if (watch.Elapsed >= observe)
                    return new GantryPoseResult(false,
                        $"Enqueue NOT confirmed: D276/D202 unchanged after {observe.TotalMilliseconds:0} ms.");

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
            var latched = _bus.ReadBits(GantryContract.ErrorBit, 1);
            if (!latched[0])
                return new GantryPoseResult(false, "No latched PLC error (M104=0); M105 was not pulsed.");

            _bus.WriteBits(GantryContract.ResetBit, new[] { true });
            // Hold M105 across at least one PLC scan before dropping it.
            Thread.Sleep(200);
            _bus.WriteBits(GantryContract.ResetBit, new[] { false });
            return new GantryPoseResult(true, "M105 pulsed to reset the PLC software error.");
        }
        catch (Exception ex)
        {
            return new GantryPoseResult(false, "Reset failed: " + ex.Message);
        }
    }

    ushort ReadErrorCode()
    {
        var word = _bus.ReadWords(GantryContract.ErrorCodeWord, 1);
        return word[0];
    }

    static bool SameWords(ushort[] a, ushort[] b)
    {
        if (a.Length != b.Length) return false;
        for (int i = 0; i < a.Length; i++)
            if (a[i] != b[i]) return false;
        return true;
    }

    static void ValidateSlotProcess(IReadOnlyList<GantrySlotProcess> slotProcess)
    {
        if (slotProcess is null)
            throw new ArgumentException("A slot process table is required.", nameof(slotProcess));
        if (slotProcess.Count != GantryContract.ProcessSlotCount)
            throw new ArgumentException(
                $"Slot process table must have exactly {GantryContract.ProcessSlotCount} entries; got {slotProcess.Count}.",
                nameof(slotProcess));
        for (int i = 0; i < slotProcess.Count; i++)
        {
            var slot = slotProcess[i]
                ?? throw new ArgumentException($"Slot process entry {i} is null.", nameof(slotProcess));
            if (!slot.HasOwnValues)
                continue; // all-zero slot inherits the validated global values
            if (slot.SpeedApproach01MmMin < 1 || slot.SpeedApproach01MmMin > GantryProcessLimits.MaxSpeedApproach01MmMin)
                throw new ArgumentException(
                    $"Slot {i} Speed_Approach must be 1..{GantryProcessLimits.MaxSpeedApproach01MmMin}; got {slot.SpeedApproach01MmMin}.",
                    nameof(slotProcess));
            if (slot.ZDown01Um < 0 || slot.ZSafe01Um < 0)
                throw new ArgumentException(
                    $"Slot {i} Z_Down / Z_Safe must be non-negative; got {slot.ZDown01Um}/{slot.ZSafe01Um}.",
                    nameof(slotProcess));
            if (slot.ZDown01Um < slot.ZSafe01Um)
                throw new ArgumentException(
                    $"Slot {i} Z_Down must not be shallower than Z_Safe; got {slot.ZDown01Um} < {slot.ZSafe01Um}.",
                    nameof(slotProcess));
        }
    }

    /// <summary>
    /// D340..D387: eight speed, Z_Down and Z_Safe DINT pairs, low word first.
    /// Slots without own values inherit the global values, so the table is always complete.
    /// </summary>
    public static ushort[] BuildSlotProcessWords(IReadOnlyList<GantrySlotProcess> slotProcess,
        GantryProcessLimits globalFallback)
    {
        if (slotProcess is null) throw new ArgumentNullException(nameof(slotProcess));
        if (globalFallback is null) throw new ArgumentNullException(nameof(globalFallback));
        if (slotProcess.Count != GantryContract.ProcessSlotCount)
            throw new ArgumentException(
                $"Expected {GantryContract.ProcessSlotCount} slots; got {slotProcess.Count}.", nameof(slotProcess));

        int n = GantryContract.ProcessSlotCount;
        var words = new ushort[n * GantryContract.ProcessSlotStride * 3];
        int o = 0;
        for (int i = 0; i < n; i++)
        {
            int speed = Resolve(slotProcess[i], globalFallback).SpeedApproach01MmMin;
            words[o++] = (ushort)(speed & 0xFFFF);
            words[o++] = (ushort)((uint)speed >> 16);
        }
        for (int i = 0; i < n; i++)
        {
            int zDown = Resolve(slotProcess[i], globalFallback).ZDown01Um;
            words[o++] = (ushort)(zDown & 0xFFFF);
            words[o++] = (ushort)((uint)zDown >> 16);
        }
        for (int i = 0; i < n; i++)
        {
            int zSafe = Resolve(slotProcess[i], globalFallback).ZSafe01Um;
            words[o++] = (ushort)(zSafe & 0xFFFF);
            words[o++] = (ushort)((uint)zSafe >> 16);
        }
        return words;
    }

    static GantrySlotProcess Resolve(GantrySlotProcess? slot, GantryProcessLimits fallback) =>
        slot is not null && slot.HasOwnValues
            ? slot
            : new GantrySlotProcess(fallback.SpeedApproach01MmMin, fallback.ZDown01Um, fallback.ZSafe01Um);

    /// <summary>
    /// M160..M167: per-slot ownership flags. A per-slot publish always sends a complete
    /// table (non-owning slots inherit global), so every flag is 1.
    /// </summary>
    public static bool[] BuildSlotProcessFlags(IReadOnlyList<GantrySlotProcess> slotProcess)
    {
        if (slotProcess is null) throw new ArgumentNullException(nameof(slotProcess));
        if (slotProcess.Count != GantryContract.ProcessSlotCount)
            throw new ArgumentException(
                $"Expected {GantryContract.ProcessSlotCount} slots; got {slotProcess.Count}.", nameof(slotProcess));

        var flags = new bool[GantryContract.SlotProcessFlagCount];
        for (int i = 0; i < flags.Length; i++)
            flags[i] = true;
        return flags;
    }

    /// <summary>D100..D105: Xc, Yc, Theta, reserved 0.</summary>
    public static ushort[] BuildPoseWords(GantryPose pose)
    {
        if (pose is null) throw new ArgumentNullException(nameof(pose));
        return new ushort[]
        {
            (ushort)(pose.Xc01Um & 0xFFFF),
            (ushort)((uint)pose.Xc01Um >> 16),
            (ushort)(pose.Yc01Um & 0xFFFF),
            (ushort)((uint)pose.Yc01Um >> 16),
            unchecked((ushort)pose.Theta001Deg),
            0, // D105 reserved
        };
    }

    /// <summary>D106..D111: global Speed_Approach, Z_Down, Z_Safe.</summary>
    public static ushort[] BuildGlobalWords(GantryProcessLimits limits)
    {
        if (limits is null) throw new ArgumentNullException(nameof(limits));
        return new ushort[]
        {
            (ushort)(limits.SpeedApproach01MmMin & 0xFFFF),
            (ushort)((uint)limits.SpeedApproach01MmMin >> 16),
            (ushort)(limits.ZDown01Um & 0xFFFF),
            (ushort)((uint)limits.ZDown01Um >> 16),
            (ushort)(limits.ZSafe01Um & 0xFFFF),
            (ushort)((uint)limits.ZSafe01Um >> 16),
        };
    }
}
