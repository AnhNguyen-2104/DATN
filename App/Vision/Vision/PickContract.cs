using System;

namespace PlateVision50.Vision;

public enum PickRejectReason
{
    None = 0,
    VersionUnsupported,
    SequenceNotIncreasing,
    ProductIdInvalid,
    PoseOutOfRange,
    PlaceOutOfRange,
    ChecksumMismatch,
    FrameStale,
    CalibrationMissing,
    EncoderInvalid,
    SlotInvalid,
    ConveyorNotIdle,
    TrayFull,
    RuntimeNotAuthorized,
    NotArmed,
    CorrelationMissing,
    FlagsInvalid,
    FrameLengthInvalid,
    EpochUnverified,
    EpochMismatch,
}

[Flags]
public enum PickJobFlags : ushort
{
    None = 0,
    Fresh = 1,
    Calibrated = 2,
    EncoderValid = 4,
    SlotValid = 8,
    TrayReset = 16,
}

public sealed record PickJobLimits(
    double MaxAbsPickXmm,
    double MaxAbsPickYmm,
    double MaxAbsThetaDeg,
    double MaxAbsPlaceXmm,
    double MaxAbsPlaceYmm,
    double MaxAbsPlaceThetaDeg)
{
    public static PickJobLimits Default { get; } = new(1000, 1000, 45, 2000, 2000, 45);
}

public sealed record PickJob(
    byte Version,
    int Seq,
    int ProductId,
    int SourceTrackKey,
    int EncoderCountAtCapture,
    long CapturedUnixMs,
    int Epoch,
    int PickX01Um,
    int PickY01Um,
    int PickTheta00001Deg,
    int PlaceSlot,
    int PlaceX01Um,
    int PlaceY01Um,
    int PlaceTheta00001Deg,
    PickJobFlags Flags);

public static class PickContract
{
    public const byte VersionCurrent = 1;
    public const int WordCount = 24;
    public const int ChecksumIndex = 23;
    public const int MaxSlotIndex = 65535;
    public const int MaxEpoch = 32767;
    internal const int MaxWireUnsigned = 65535;

    public const PickJobFlags RequiredFlags = PickJobFlags.Fresh | PickJobFlags.Calibrated
        | PickJobFlags.EncoderValid | PickJobFlags.SlotValid;

    const double MmToUnit = 10000.0;
    const double DegToUnit = 100000.0;
    const int FlagsWordIndex = 11;
    const int CaptureWordIndex = 20;
    const int EpochWordIndex = 22;

    public static bool TryCreate(
        byte version,
        int seq,
        int productId,
        int sourceTrackKey,
        int encoderCount,
        long capturedUnixMs,
        int epoch,
        double pickXmm,
        double pickYmm,
        double pickThetaDeg,
        int placeSlot,
        double placeXmm,
        double placeYmm,
        double placeThetaDeg,
        PickJobFlags flags,
        PickJobLimits limits,
        out PickJob? job,
        out PickRejectReason reason)
    {
        job = null;
        if (version != VersionCurrent)
        {
            reason = PickRejectReason.VersionUnsupported;
            return false;
        }
        if (epoch < 1 || epoch > MaxEpoch)
        {
            reason = PickRejectReason.VersionUnsupported;
            return false;
        }
        if (seq <= 0 || seq > MaxWireUnsigned)
        {
            reason = PickRejectReason.SequenceNotIncreasing;
            return false;
        }
        if (productId <= 0 || productId > MaxWireUnsigned)
        {
            reason = PickRejectReason.ProductIdInvalid;
            return false;
        }
        if (capturedUnixMs <= 0 || unchecked((uint)capturedUnixMs) == 0)
        {
            reason = PickRejectReason.FrameStale;
            return false;
        }
        if ((flags & RequiredFlags) != RequiredFlags)
        {
            reason = PickRejectReason.FlagsInvalid;
            return false;
        }
        if (limits is null)
        {
            reason = PickRejectReason.PoseOutOfRange;
            return false;
        }
        if (!TryScale(pickXmm, MmToUnit, limits.MaxAbsPickXmm, out int pickX)
            || !TryScale(pickYmm, MmToUnit, limits.MaxAbsPickYmm, out int pickY)
            || !TryScale(pickThetaDeg, DegToUnit, limits.MaxAbsThetaDeg, out int pickTheta))
        {
            reason = PickRejectReason.PoseOutOfRange;
            return false;
        }
        if (!TryScale(placeXmm, MmToUnit, limits.MaxAbsPlaceXmm, out int placeX)
            || !TryScale(placeYmm, MmToUnit, limits.MaxAbsPlaceYmm, out int placeY)
            || !TryScale(placeThetaDeg, DegToUnit, limits.MaxAbsPlaceThetaDeg, out int placeTheta))
        {
            reason = PickRejectReason.PlaceOutOfRange;
            return false;
        }
        if (placeSlot < 0 || placeSlot > MaxSlotIndex)
        {
            reason = PickRejectReason.SlotInvalid;
            return false;
        }

        job = new PickJob(version, seq, productId, sourceTrackKey, encoderCount, capturedUnixMs, epoch,
            pickX, pickY, pickTheta, placeSlot, placeX, placeY, placeTheta, flags);
        reason = PickRejectReason.None;
        return true;
    }

    public static ushort[] ToWords(PickJob job) => ToWords(job, PickJobLimits.Default);

    public static ushort[] ToWords(PickJob job, PickJobLimits limits)
    {
        if (job is null) throw new ArgumentNullException(nameof(job));
        if (limits is null) throw new ArgumentNullException(nameof(limits));
        ValidateLimits(limits);
        if (job.Version != VersionCurrent)
            throw new ArgumentOutOfRangeException(nameof(job.Version), job.Version, "Version must be the current contract version.");
        if ((job.Flags & RequiredFlags) != RequiredFlags)
            throw new ArgumentOutOfRangeException(nameof(job.Flags), job.Flags, "Flags must include all required flags.");
        if (job.PlaceSlot < 0 || job.PlaceSlot > MaxSlotIndex)
            throw new ArgumentOutOfRangeException(nameof(job.PlaceSlot), job.PlaceSlot, "PlaceSlot must be within 0..65535.");
        if (!InRange(job.PickX01Um, MmToUnit, limits.MaxAbsPickXmm))
            throw new ArgumentOutOfRangeException(nameof(job.PickX01Um), job.PickX01Um, "Pick X is outside the configured limits.");
        if (!InRange(job.PickY01Um, MmToUnit, limits.MaxAbsPickYmm))
            throw new ArgumentOutOfRangeException(nameof(job.PickY01Um), job.PickY01Um, "Pick Y is outside the configured limits.");
        if (!InRange(job.PickTheta00001Deg, DegToUnit, limits.MaxAbsThetaDeg))
            throw new ArgumentOutOfRangeException(nameof(job.PickTheta00001Deg), job.PickTheta00001Deg, "Pick theta is outside the configured limits.");
        if (!InRange(job.PlaceX01Um, MmToUnit, limits.MaxAbsPlaceXmm))
            throw new ArgumentOutOfRangeException(nameof(job.PlaceX01Um), job.PlaceX01Um, "Place X is outside the configured limits.");
        if (!InRange(job.PlaceY01Um, MmToUnit, limits.MaxAbsPlaceYmm))
            throw new ArgumentOutOfRangeException(nameof(job.PlaceY01Um), job.PlaceY01Um, "Place Y is outside the configured limits.");
        if (!InRange(job.PlaceTheta00001Deg, DegToUnit, limits.MaxAbsPlaceThetaDeg))
            throw new ArgumentOutOfRangeException(nameof(job.PlaceTheta00001Deg), job.PlaceTheta00001Deg, "Place theta is outside the configured limits.");
        if (job.ProductId <= 0 || job.ProductId > MaxWireUnsigned)
            throw new ArgumentOutOfRangeException(nameof(job.ProductId), job.ProductId, "ProductId must be within 1..65535.");
        if (job.Seq <= 0 || job.Seq > MaxWireUnsigned)
            throw new ArgumentOutOfRangeException(nameof(job.Seq), job.Seq, "Seq must be within 1..65535.");
        if (job.Epoch < 1 || job.Epoch > MaxEpoch)
            throw new ArgumentOutOfRangeException(nameof(job.Epoch), job.Epoch, "Epoch must be within 1..32767.");
        if (job.CapturedUnixMs <= 0 || unchecked((uint)job.CapturedUnixMs) == 0)
            throw new ArgumentOutOfRangeException(nameof(job.CapturedUnixMs), job.CapturedUnixMs, "CapturedUnixMs must be positive with a nonzero low 32 bits.");

        var words = new ushort[WordCount];
        WriteInt32(words, 0, job.PickX01Um);
        WriteInt32(words, 2, job.PickY01Um);
        WriteInt32(words, 4, job.PickTheta00001Deg);
        words[6] = (ushort)(job.ProductId & 0xFFFF);
        WriteInt32(words, 7, job.SourceTrackKey);
        WriteInt32(words, 9, job.EncoderCountAtCapture);
        // Low byte carries flags; high byte carries the contract version.
        words[FlagsWordIndex] = (ushort)(((int)job.Flags & 0x00FF) | (job.Version << 8));
        words[12] = (ushort)(job.Seq & 0xFFFF);
        words[13] = (ushort)(job.PlaceSlot & 0xFFFF);
        WriteInt32(words, 14, job.PlaceX01Um);
        WriteInt32(words, 16, job.PlaceY01Um);
        WriteInt32(words, 18, job.PlaceTheta00001Deg);
        uint captureLow = (uint)(job.CapturedUnixMs & 0xFFFFFFFFL);
        words[CaptureWordIndex] = (ushort)(captureLow & 0xFFFF);
        words[CaptureWordIndex + 1] = (ushort)(captureLow >> 16);
        words[EpochWordIndex] = (ushort)(job.Epoch & 0xFFFF);
        words[ChecksumIndex] = ComputeChecksum(words.AsSpan(0, ChecksumIndex));
        return words;
    }

    static void ValidateLimits(PickJobLimits limits)
    {
        if (!double.IsFinite(limits.MaxAbsPickXmm) || limits.MaxAbsPickXmm < 0
            || !double.IsFinite(limits.MaxAbsPickYmm) || limits.MaxAbsPickYmm < 0
            || !double.IsFinite(limits.MaxAbsThetaDeg) || limits.MaxAbsThetaDeg < 0
            || !double.IsFinite(limits.MaxAbsPlaceXmm) || limits.MaxAbsPlaceXmm < 0
            || !double.IsFinite(limits.MaxAbsPlaceYmm) || limits.MaxAbsPlaceYmm < 0
            || !double.IsFinite(limits.MaxAbsPlaceThetaDeg) || limits.MaxAbsPlaceThetaDeg < 0)
            throw new ArgumentOutOfRangeException(nameof(limits), limits, "Pose limits must be finite and non-negative.");
    }

    public static bool TryParse(
        ReadOnlySpan<ushort> words,
        PickJobLimits limits,
        out PickJob? job,
        out PickRejectReason reason)
    {
        job = null;
        if (words.Length != WordCount)
        {
            reason = PickRejectReason.FrameLengthInvalid;
            return false;
        }
        if (words[ChecksumIndex] != ComputeChecksum(words.Slice(0, ChecksumIndex)))
        {
            reason = PickRejectReason.ChecksumMismatch;
            return false;
        }
        if (limits is null)
        {
            reason = PickRejectReason.PoseOutOfRange;
            return false;
        }

        int encodedVersion = words[FlagsWordIndex] >> 8;
        int version = encodedVersion == 0 ? VersionCurrent : encodedVersion;
        if (version != VersionCurrent)
        {
            reason = PickRejectReason.VersionUnsupported;
            return false;
        }
        int productId = words[6];
        if (productId <= 0)
        {
            reason = PickRejectReason.ProductIdInvalid;
            return false;
        }

        int pickX = ReadInt32(words, 0);
        int pickY = ReadInt32(words, 2);
        int pickTheta = ReadInt32(words, 4);
        int sourceTrackKey = ReadInt32(words, 7);
        int encoderCount = ReadInt32(words, 9);
        var flags = (PickJobFlags)(words[FlagsWordIndex] & 0x00FF);
        int seq = words[12];
        int placeSlot = words[13];
        int placeX = ReadInt32(words, 14);
        int placeY = ReadInt32(words, 16);
        int placeTheta = ReadInt32(words, 18);
        // Only the low 32 bits of CapturedUnixMs are on the wire; values above 2^32 ms are not representable.
        long capturedUnixMs = (uint)((uint)words[CaptureWordIndex] | ((uint)words[CaptureWordIndex + 1] << 16));
        int epoch = words[EpochWordIndex];
        if (epoch < 1 || epoch > MaxEpoch)
        {
            reason = PickRejectReason.VersionUnsupported;
            return false;
        }
        if (capturedUnixMs == 0)
        {
            reason = PickRejectReason.FrameStale;
            return false;
        }
        if (seq <= 0 || (flags & RequiredFlags) != RequiredFlags)
        {
            reason = seq <= 0 ? PickRejectReason.SequenceNotIncreasing : PickRejectReason.FlagsInvalid;
            return false;
        }

        if (!InRange(pickX, MmToUnit, limits.MaxAbsPickXmm)
            || !InRange(pickY, MmToUnit, limits.MaxAbsPickYmm)
            || !InRange(pickTheta, DegToUnit, limits.MaxAbsThetaDeg))
        {
            reason = PickRejectReason.PoseOutOfRange;
            return false;
        }
        if (!InRange(placeX, MmToUnit, limits.MaxAbsPlaceXmm)
            || !InRange(placeY, MmToUnit, limits.MaxAbsPlaceYmm)
            || !InRange(placeTheta, DegToUnit, limits.MaxAbsPlaceThetaDeg))
        {
            reason = PickRejectReason.PlaceOutOfRange;
            return false;
        }
        if (placeSlot < 0 || placeSlot > MaxSlotIndex)
        {
            reason = PickRejectReason.SlotInvalid;
            return false;
        }

        job = new PickJob((byte)version, seq, productId, sourceTrackKey, encoderCount, capturedUnixMs, epoch,
            pickX, pickY, pickTheta, placeSlot, placeX, placeY, placeTheta, flags);
        reason = PickRejectReason.None;
        return true;
    }

    public static ushort ComputeChecksum(ReadOnlySpan<ushort> firstTwentyThreeWords)
    {
        int sum = 0;
        int count = Math.Min(firstTwentyThreeWords.Length, ChecksumIndex);
        for (int i = 0; i < count; i++)
            sum = (sum + firstTwentyThreeWords[i]) & 0xFFFF;
        return (ushort)sum;
    }

    static bool TryScale(double value, double scale, double maxAbs, out int scaled)
    {
        scaled = 0;
        if (!double.IsFinite(value) || !double.IsFinite(maxAbs) || maxAbs < 0) return false;
        double scaledD = Math.Round(value * scale, MidpointRounding.AwayFromZero);
        if (!double.IsFinite(scaledD) || scaledD < int.MinValue || scaledD > int.MaxValue) return false;
        int candidate = (int)scaledD;
        if (Math.Abs(candidate / scale) > maxAbs) return false;
        scaled = candidate;
        return true;
    }

    static bool InRange(int scaled, double scale, double maxAbs)
    {
        if (!double.IsFinite(maxAbs) || maxAbs < 0) return false;
        return Math.Abs(scaled / scale) <= maxAbs;
    }

    static void WriteInt32(ushort[] words, int index, int value)
    {
        words[index] = (ushort)(value & 0xFFFF);
        words[index + 1] = (ushort)((value >> 16) & 0xFFFF);
    }

    static int ReadInt32(ReadOnlySpan<ushort> words, int index) =>
        (int)((uint)words[index] | ((uint)words[index + 1] << 16));
}

public sealed class PickSequenceGate
{
    readonly int _initialSeq;
    int _lastSeq;

    public PickSequenceGate(int initialSeq = 0)
    {
        _initialSeq = initialSeq;
        _lastSeq = initialSeq;
    }

    public int LastSeq => _lastSeq;

    public bool TryAccept(int seq, out PickRejectReason reason)
    {
        if (seq <= 0 || seq > PickContract.MaxWireUnsigned || seq <= _lastSeq)
        {
            reason = PickRejectReason.SequenceNotIncreasing;
            return false;
        }
        _lastSeq = seq;
        reason = PickRejectReason.None;
        return true;
    }

    public void Reset() => _lastSeq = _initialSeq;
}

public static class PickFreshness
{
    public const int DefaultMaxAgeMs = 300;

    public static bool IsFresh(long capturedUnixMs, long nowUnixMs, int maxAgeMs, out PickRejectReason reason)
    {
        if (capturedUnixMs <= 0 || unchecked((uint)capturedUnixMs) == 0
            || maxAgeMs <= 0 || nowUnixMs < capturedUnixMs || nowUnixMs - capturedUnixMs > maxAgeMs)
        {
            reason = PickRejectReason.FrameStale;
            return false;
        }
        reason = PickRejectReason.None;
        return true;
    }

    // Wrap-aware age for a parsed job whose capture time is only the low 32-bit word.
    // The unsigned difference is exact for spans below 2^31 ms; longer spans are rejected.
    public static bool IsFreshWire(uint capturedLow32Ms, long nowUnixMs, int maxAgeMs, out PickRejectReason reason)
    {
        if (capturedLow32Ms == 0 || maxAgeMs <= 0)
        {
            reason = PickRejectReason.FrameStale;
            return false;
        }
        uint age = unchecked((uint)nowUnixMs - capturedLow32Ms);
        if (age > (uint)maxAgeMs)
        {
            reason = PickRejectReason.FrameStale;
            return false;
        }
        reason = PickRejectReason.None;
        return true;
    }
}

public sealed record ConveyorSample(
    int EncoderCount,
    int Speed01MmS,
    bool Qd62Ready,
    bool Qd62Fault,
    bool VirtualMode,
    long SampledUnixMs);

public static class ConveyorGate
{
    public const double MmPerCount = 0.11911875;
    public const int DefaultMaxSampleAgeMs = 300;

    public static bool IsValid(ConveyorSample sample, long nowUnixMs, int maxAgeMs, out PickRejectReason reason)
    {
        if (sample is null
            || maxAgeMs <= 0
            || nowUnixMs < sample.SampledUnixMs
            || nowUnixMs - sample.SampledUnixMs > maxAgeMs
            || sample.Qd62Fault
            || !sample.Qd62Ready
            || sample.VirtualMode)
        {
            reason = PickRejectReason.EncoderInvalid;
            return false;
        }
        reason = PickRejectReason.None;
        return true;
    }

    public static bool IsStationary(ConveyorSample a, ConveyorSample b)
    {
        if (a is null || b is null) return false;
        return a.EncoderCount == b.EncoderCount
            && a.Qd62Ready && b.Qd62Ready
            && !a.Qd62Fault && !b.Qd62Fault;
    }

    public static double PositionMm(int encoderCount) => encoderCount * MmPerCount;
}
