using System;
using PlateVision50.Vision;

namespace PlateVision50.Tests;

/// <summary>
/// Offline tests for the pick job word contract, sequence/freshness gates and
/// conveyor sample validity. No PLC, socket, camera or device is touched.
/// </summary>
public static class PickContractTests
{
    public static (int Passed, int Failed) RunAll()
    {
        int passed = 0, failed = 0;

        void Run(string name, Action test)
        {
            try
            {
                test();
                passed++;
                Console.WriteLine("PASS " + name);
            }
            catch (Exception ex)
            {
                failed++;
                Console.WriteLine($"FAIL {name}: {ex.GetType().Name}: {ex.Message}");
            }
        }

        Run("PickContract round-trips ToWords/TryParse", RoundTrip);
        Run("PickContract rejects ProductId above u16 before packing", ProductIdAboveU16Rejected);
        Run("PickContract rejects Seq above u16 before packing", SeqAboveU16Rejected);
        Run("PickContract rejects zero CaptureMs at creation and parsing", CaptureMsZeroRejected);
        Run("PickContract round-trips CaptureMs high bit", CaptureMsHighBitRoundTrip);
        Run("PickContract ToWords rejects malformed producer fields", ToWordsRejectsMalformedProducerFields);
        Run("PickContract ToWords rejects invalid version/flags/slot/pose", ToWordsRejectsWireInvariants);
        Run("PickContract ToWords honors custom pose limits", ToWordsHonorsCustomLimits);
        Run("PickContract packs negative pick X low word first", LowWordFirstNegative);
        Run("PickContract checksum changes when a data word changes", ChecksumChangesWithData);
        Run("PickContract checksum changes when Epoch or CaptureMs changes", ChecksumChangesWithEpochAndCapture);
        Run("PickContract replays CaptureMs below 2^32", CaptureMsRoundTrip);
        Run("PickContract accepts epoch 32767 and rejects 0 and 32768", EpochBounds);
        Run("PickContract parser rejects epoch zero and above 32767", ParseEpochZeroAndOverflowRejected);
        Run("PickContract rejects a 21-word payload", ShortInputRejected);
        Run("PickContract rejects a 25-word payload", OversizeInputRejected);
        Run("PickContract rejects product id 0", ProductIdZeroRejected);
        Run("PickContract rejects sequence 0", SeqZeroRejected);
        Run("PickContract rejects missing required flags", MissingFlagsRejected);
        Run("PickContract parser rejects zero product/seq and empty flags", ParseRejectsInvalidFields);
        Run("PickContract rejects wrong version", WrongVersionRejected);
        Run("PickContract rejects bad checksum", BadChecksumRejected);
        Run("PickContract rejects negative product id", NegativeProductIdRejected);
        Run("PickContract rejects pick X beyond limit", PickXBeyondLimitRejected);
        Run("PickContract rejects theta 45.01", ThetaTooLargeRejected);
        Run("PickContract rejects place out of range", PlaceOutOfRangeRejected);
        Run("PickContract accepts negative pick within limit", NegativePickAccepted);
        Run("PickContract accepts slot 65535 and rejects 65536", SlotBounds);
        Run("PickSequenceGate enforces strict increase and Reset reuses", SequenceGate);
        Run("PickSequenceGate rejects seq outside 1..65535 without advancing", SequenceGateUpperBound);
        Run("PickFreshness rejects stale/future/zero max age", Freshness);
        Run("ConveyorGate rejects not-ready and virtual samples", ConveyorValidity);
        Run("ConveyorGate IsStationary compares encoder counts", Stationary);
        Run("ConveyorGate PositionMm(1440) is 171.531", PositionMm);

        return (passed, failed);
    }

    static PickJob NewJob()
    {
        bool ok = PickContract.TryCreate(PickContract.VersionCurrent, 1, 7, 0, 0, 1, 1,
            10, 20, 5, 3, 100, 200, 10, PickContract.RequiredFlags, PickJobLimits.Default,
            out var job, out var reason);
        Assert(ok && job is not null, $"NewJob create failed: {reason}");
        return job!;
    }

    static void ProductIdAboveU16Rejected()
    {
        bool created = PickContract.TryCreate(PickContract.VersionCurrent, 1, 65536, 0, 0, 1, 1,
            0, 0, 0, 0, 0, 0, 0, PickContract.RequiredFlags, PickJobLimits.Default,
            out _, out var reason);
        Assert(!created && reason == PickRejectReason.ProductIdInvalid,
            $"ProductId 65536 gave {reason}");
    }

    static void SeqAboveU16Rejected()
    {
        bool created = PickContract.TryCreate(PickContract.VersionCurrent, 65536, 1, 0, 0, 1, 1,
            0, 0, 0, 0, 0, 0, 0, PickContract.RequiredFlags, PickJobLimits.Default,
            out _, out var reason);
        Assert(!created && reason == PickRejectReason.SequenceNotIncreasing,
            $"Seq 65536 gave {reason}");
    }

    static void CaptureMsZeroRejected()
    {
        bool created = PickContract.TryCreate(PickContract.VersionCurrent, 1, 1, 0, 0, 0, 1,
            0, 0, 0, 0, 0, 0, 0, PickContract.RequiredFlags, PickJobLimits.Default,
            out _, out var createReason);
        Assert(!created && createReason == PickRejectReason.FrameStale,
            $"CaptureMs=0 creation gave {createReason}");
        bool wrappedZeroCreated = PickContract.TryCreate(PickContract.VersionCurrent, 1, 1, 0, 0, 0x1_0000_0000L, 1,
            0, 0, 0, 0, 0, 0, 0, PickContract.RequiredFlags, PickJobLimits.Default,
            out _, out var wrappedReason);
        Assert(!wrappedZeroCreated && wrappedReason == PickRejectReason.FrameStale,
            $"CaptureMs=2^32 creation gave {wrappedReason}");
        Assert(!PickFreshness.IsFreshWire(0, 10, 300, out var wireZeroReason)
            && wireZeroReason == PickRejectReason.FrameStale,
            $"IsFreshWire(0) gave {wireZeroReason}");

        var words = PickContract.ToWords(NewJob());
        words[20] = 0;
        words[21] = 0;
        words[PickContract.ChecksumIndex] = PickContract.ComputeChecksum(words.AsSpan(0, PickContract.ChecksumIndex));
        Assert(!PickContract.TryParse(words, PickJobLimits.Default, out _, out var parseReason)
            && parseReason == PickRejectReason.FrameStale,
            $"CaptureMs=0 parse gave {parseReason}");
    }

    static void CaptureMsHighBitRoundTrip()
    {
        const long capture = 0x80000000L;
        bool created = PickContract.TryCreate(PickContract.VersionCurrent, 1, 1, 0, 0, capture, 1,
            0, 0, 0, 0, 0, 0, 0, PickContract.RequiredFlags, PickJobLimits.Default,
            out var job, out var reason);
        Assert(created && job is not null, $"high-bit CaptureMs creation gave {reason}");
        var words = PickContract.ToWords(job!);
        Assert(words[20] == 0 && words[21] == 0x8000,
            $"CaptureMs words were 0x{words[21]:X4}{words[20]:X4}");
        Assert(PickContract.TryParse(words, PickJobLimits.Default, out var parsed, out var parseReason)
            && parsed!.CapturedUnixMs == capture,
            $"high-bit CaptureMs parse gave {parseReason}, {parsed?.CapturedUnixMs}");
        Assert(PickFreshness.IsFreshWire((uint)parsed!.CapturedUnixMs, 0x80000050L, 300, out var wireHighReason)
            && wireHighReason == PickRejectReason.None,
            $"IsFreshWire(0x80000000) gave {wireHighReason}");
    }

    static void ToWordsRejectsWireInvariants()
    {
        AssertThrowsArgumentOutOfRange(() => PickContract.ToWords(NewJob() with { Version = 0 }), "Version", (byte)0);
        AssertThrowsArgumentOutOfRange(() => PickContract.ToWords(NewJob() with { Flags = PickJobFlags.Fresh }), "Flags", PickJobFlags.Fresh);
        AssertThrowsArgumentOutOfRange(() => PickContract.ToWords(NewJob() with { PlaceSlot = -1 }), "PlaceSlot", -1);
        AssertThrowsArgumentOutOfRange(() => PickContract.ToWords(NewJob() with { PlaceSlot = 65536 }), "PlaceSlot", 65536);
        AssertThrowsArgumentOutOfRange(() => PickContract.ToWords(NewJob() with { PickX01Um = 10_000_001 }), "PickX01Um", 10_000_001);
        AssertThrowsArgumentOutOfRange(() => PickContract.ToWords(NewJob() with { PickY01Um = -10_000_001 }), "PickY01Um", -10_000_001);
        AssertThrowsArgumentOutOfRange(() => PickContract.ToWords(NewJob() with { PickTheta00001Deg = 4_500_001 }), "PickTheta00001Deg", 4_500_001);
        AssertThrowsArgumentOutOfRange(() => PickContract.ToWords(NewJob() with { PlaceX01Um = 20_000_001 }), "PlaceX01Um", 20_000_001);
        AssertThrowsArgumentOutOfRange(() => PickContract.ToWords(NewJob() with { PlaceY01Um = -20_000_001 }), "PlaceY01Um", -20_000_001);
        AssertThrowsArgumentOutOfRange(() => PickContract.ToWords(NewJob() with { PlaceTheta00001Deg = 4_500_001 }), "PlaceTheta00001Deg", 4_500_001);
        Assert(PickContract.ToWords(NewJob()).Length == PickContract.WordCount, "valid job must still pack");
    }

    static void ToWordsHonorsCustomLimits()
    {
        var job = NewJob() with { PickX01Um = 15_000_000 };
        var tight = PickJobLimits.Default with { MaxAbsPickXmm = 1_000 };
        AssertThrowsArgumentOutOfRange(() => PickContract.ToWords(job, tight), "PickX01Um", job.PickX01Um);
        var loose = PickJobLimits.Default with { MaxAbsPickXmm = 1_500 };
        var words = PickContract.ToWords(job, loose);
        Assert(PickContract.TryParse(words, loose, out var parsed, out var reason)
            && parsed!.PickX01Um == job.PickX01Um, $"custom limits round-trip failed: {reason}");
        var coordinator = new MovingPickCoordinator(MovingPickConfig.DisarmedDefault);
        var previewJob = NewJob() with { Epoch = coordinator.Tray.ResetEpoch };
        var previewWords = PickContract.ToWords(previewJob);
        Assert(PickContract.TryParse(previewWords, PickJobLimits.Default, out var previewParsed, out var previewReason)
            && previewParsed!.Epoch == coordinator.Tray.ResetEpoch && coordinator.Tray.ResetEpoch == 1,
            $"preview epoch round-trip failed: {previewReason}");
        AssertThrowsArgumentNull(() => PickContract.ToWords(job, null!), "limits");
        AssertThrowsArgumentOutOfRange(() => PickContract.ToWords(job, PickJobLimits.Default with { MaxAbsPickXmm = double.NaN }), "limits");
        AssertThrowsArgumentOutOfRange(() => PickContract.ToWords(job, PickJobLimits.Default with { MaxAbsPickXmm = -1 }), "limits");
    }

    static void ToWordsRejectsMalformedProducerFields()
    {
        AssertThrowsArgumentOutOfRange(() => PickContract.ToWords(NewJob() with { ProductId = 65537 }), "ProductId");
        AssertThrowsArgumentOutOfRange(() => PickContract.ToWords(NewJob() with { Seq = 65537 }), "Seq");
        AssertThrowsArgumentOutOfRange(() => PickContract.ToWords(NewJob() with { Epoch = PickContract.MaxEpoch + 1 }), "Epoch");
        AssertThrowsArgumentOutOfRange(() => PickContract.ToWords(NewJob() with { CapturedUnixMs = -1 }), "CapturedUnixMs");
        var wideCapture = PickContract.ToWords(NewJob() with { CapturedUnixMs = 0x1_0000_0001L });
        Assert(wideCapture[20] == 1 && wideCapture[21] == 0, "positive wide capture must pack its nonzero low 32 bits");
        var productWords = PickContract.ToWords(NewJob());
        productWords[6] = 0;
        productWords[PickContract.ChecksumIndex] = PickContract.ComputeChecksum(productWords.AsSpan(0, PickContract.ChecksumIndex));
        Assert(!PickContract.TryParse(productWords, PickJobLimits.Default, out _, out var productReason)
            && productReason == PickRejectReason.ProductIdInvalid, $"mutated product wire parsed as {productReason}");

        var seqWords = PickContract.ToWords(NewJob());
        seqWords[12] = 0;
        seqWords[PickContract.ChecksumIndex] = PickContract.ComputeChecksum(seqWords.AsSpan(0, PickContract.ChecksumIndex));
        Assert(!PickContract.TryParse(seqWords, PickJobLimits.Default, out _, out var seqReason)
            && seqReason == PickRejectReason.SequenceNotIncreasing, $"mutated sequence wire parsed as {seqReason}");
    }

    static void AssertThrowsArgumentNull(Action action, string field)
    {
        try
        {
            action();
            throw new InvalidOperationException($"{field} was accepted");
        }
        catch (ArgumentNullException ex)
        {
            Assert(ex.ParamName == field, $"{field} rejection named {ex.ParamName}");
        }
    }

    static void AssertThrowsArgumentOutOfRange(Action action, string field, object? expectedValue = null)
    {
        try
        {
            action();
            throw new InvalidOperationException($"{field} was accepted");
        }
        catch (ArgumentOutOfRangeException ex)
        {
            Assert(ex.ParamName == field, $"{field} rejection named {ex.ParamName}");
            if (expectedValue is not null)
                Assert(Equals(ex.ActualValue, expectedValue), $"{field} rejection value was {ex.ActualValue}");
        }
    }


    static void RoundTrip()
    {
        var limits = PickJobLimits.Default;
        var flags = PickJobFlags.Fresh | PickJobFlags.Calibrated | PickJobFlags.EncoderValid
            | PickJobFlags.SlotValid | PickJobFlags.TrayReset;
        bool created = PickContract.TryCreate(PickContract.VersionCurrent, 7, 42, 3, 123456,
            1_700_000_000, 9, -12.345, 1.0, 0.5, 65535, 1999.9999, -2000, -45.0, flags, limits,
            out var job, out var reason);
        Assert(created && reason == PickRejectReason.None && job is not null,
            $"create failed: {reason}");

        var words = PickContract.ToWords(job!);
        Assert(words.Length == PickContract.WordCount, $"word count was {words.Length}");

        bool parsed = PickContract.TryParse(words, limits, out var back, out var parseReason);
        Assert(parsed && parseReason == PickRejectReason.None, $"parse failed: {parseReason}");
        Assert(back == job, "round trip changed the job");
    }

    static void LowWordFirstNegative()
    {
        bool created = PickContract.TryCreate(PickContract.VersionCurrent, 1, 1, 0, 0, 1, 1,
            -12.345, 0, 0, 0, 0, 0, 0, PickContract.RequiredFlags, PickJobLimits.Default,
            out var job, out var reason);
        Assert(created && job is not null, $"create failed: {reason}");

        var words = PickContract.ToWords(job!);
        Assert(words[0] == 0x1DC6, $"low word was 0x{words[0]:X4}");
        Assert(words[1] == 0xFFFE, $"high word was 0x{words[1]:X4}");
    }

    static void ChecksumChangesWithData()
    {
        var a = PickContract.ToWords(NewJob());
        var b = (ushort[])a.Clone();
        b[6] = (ushort)(b[6] ^ 0x0001);

        ushort ca = PickContract.ComputeChecksum(a.AsSpan(0, PickContract.ChecksumIndex));
        ushort cb = PickContract.ComputeChecksum(b.AsSpan(0, PickContract.ChecksumIndex));
        Assert(ca != cb, $"checksum did not change: 0x{ca:X4}");
    }

    static void ChecksumChangesWithEpochAndCapture()
    {
        var a = PickContract.ToWords(NewJob());
        var withEpoch = (ushort[])a.Clone();
        withEpoch[22] = (ushort)(withEpoch[22] ^ 0x0001);
        var withCapture = (ushort[])a.Clone();
        withCapture[20] = (ushort)(withCapture[20] ^ 0x0001);

        ushort ca = PickContract.ComputeChecksum(a.AsSpan(0, PickContract.ChecksumIndex));
        ushort cEpoch = PickContract.ComputeChecksum(withEpoch.AsSpan(0, PickContract.ChecksumIndex));
        ushort cCapture = PickContract.ComputeChecksum(withCapture.AsSpan(0, PickContract.ChecksumIndex));
        Assert(ca != cEpoch, $"checksum ignored Epoch change: 0x{ca:X4}");
        Assert(ca != cCapture, $"checksum ignored CaptureMs change: 0x{ca:X4}");
    }

    static void CaptureMsRoundTrip()
    {
        const long captured = 1_700_000_000;
        bool created = PickContract.TryCreate(PickContract.VersionCurrent, 1, 1, 0, 0,
            captured, 12, 0, 0, 0, 0, 0, 0, 0, PickContract.RequiredFlags, PickJobLimits.Default,
            out var job, out var reason);
        Assert(created && job is not null, $"create failed: {reason}");

        var words = PickContract.ToWords(job!);
        bool parsed = PickContract.TryParse(words, PickJobLimits.Default, out var back, out var parseReason);
        Assert(parsed && back is not null, $"parse failed: {parseReason}");
        Assert(back!.CapturedUnixMs == captured, $"capture was {back.CapturedUnixMs}, expected {captured}");
        Assert(back.Epoch == 12, $"epoch was {back.Epoch}");
    }

    static void EpochBounds()
    {
        bool accepted = PickContract.TryCreate(PickContract.VersionCurrent, 1, 1, 0, 0, 1, 32767,
            0, 0, 0, 0, 0, 0, 0, PickContract.RequiredFlags, PickJobLimits.Default,
            out var job, out var acceptReason);
        Assert(accepted && job is not null && job.Epoch == 32767,
            $"epoch 32767 rejected: {acceptReason}");

        bool zeroRejected = PickContract.TryCreate(PickContract.VersionCurrent, 1, 1, 0, 0, 1, 0,
            0, 0, 0, 0, 0, 0, 0, PickContract.RequiredFlags, PickJobLimits.Default,
            out _, out var zeroReason);
        Assert(!zeroRejected && zeroReason == PickRejectReason.VersionUnsupported,
            $"epoch 0 gave {zeroReason}");

        bool rejected = PickContract.TryCreate(PickContract.VersionCurrent, 1, 1, 0, 0, 1, 32768,
            0, 0, 0, 0, 0, 0, 0, PickContract.RequiredFlags, PickJobLimits.Default,
            out _, out var rejectReason);
        Assert(!rejected && rejectReason == PickRejectReason.VersionUnsupported,
            $"epoch 32768 gave {rejectReason}");
    }

    static void ParseEpochZeroAndOverflowRejected()
    {
        var zeroWords = PickContract.ToWords(NewJob());
        zeroWords[22] = 0;
        zeroWords[PickContract.ChecksumIndex] =
            PickContract.ComputeChecksum(zeroWords.AsSpan(0, PickContract.ChecksumIndex));
        Assert(!PickContract.TryParse(zeroWords, PickJobLimits.Default, out _, out var zeroReason)
            && zeroReason == PickRejectReason.VersionUnsupported,
            $"epoch 0 parse gave {zeroReason}");

        var overWords = PickContract.ToWords(NewJob());
        overWords[22] = 32768;
        overWords[PickContract.ChecksumIndex] =
            PickContract.ComputeChecksum(overWords.AsSpan(0, PickContract.ChecksumIndex));
        Assert(!PickContract.TryParse(overWords, PickJobLimits.Default, out _, out var overReason)
            && overReason == PickRejectReason.VersionUnsupported,
            $"epoch 32768 parse gave {overReason}");
    }

    static void ShortInputRejected()
    {
        var words = PickContract.ToWords(NewJob());
        bool parsed = PickContract.TryParse(words.AsSpan(0, 21), PickJobLimits.Default, out _, out var reason);
        Assert(!parsed && reason == PickRejectReason.FrameLengthInvalid,
            $"21-word payload gave {reason}");
    }

    static void OversizeInputRejected()
    {
        var words = PickContract.ToWords(NewJob());
        var extended = new ushort[PickContract.WordCount + 1];
        words.CopyTo(extended, 0);
        bool parsed = PickContract.TryParse(extended, PickJobLimits.Default, out _, out var reason);
        Assert(!parsed && reason == PickRejectReason.FrameLengthInvalid,
            $"25-word payload gave {reason}");
    }

    static void WrongVersionRejected()
    {
        bool created = PickContract.TryCreate(2, 1, 1, 0, 0, 1, 1,
            10, 20, 5, 3, 100, 200, 10, PickContract.RequiredFlags, PickJobLimits.Default,
            out _, out var createReason);
        Assert(!created && createReason == PickRejectReason.VersionUnsupported,
            $"TryCreate accepted version 2 ({createReason})");

        var words = PickContract.ToWords(NewJob());
        words[11] = (ushort)((words[11] & 0x00FF) | (2 << 8));
        words[PickContract.ChecksumIndex] =
            PickContract.ComputeChecksum(words.AsSpan(0, PickContract.ChecksumIndex));

        bool parsed = PickContract.TryParse(words, PickJobLimits.Default, out _, out var parseReason);
        Assert(!parsed && parseReason == PickRejectReason.VersionUnsupported,
            $"TryParse accepted version 2 ({parseReason})");
    }

    static void BadChecksumRejected()
    {
        var words = PickContract.ToWords(NewJob());
        words[PickContract.ChecksumIndex] =
            (ushort)(words[PickContract.ChecksumIndex] ^ 0xFFFF);

        bool parsed = PickContract.TryParse(words, PickJobLimits.Default, out _, out var reason);
        Assert(!parsed && reason == PickRejectReason.ChecksumMismatch,
            $"bad checksum gave {reason}");
    }

    static void NegativeProductIdRejected()
    {
        bool created = PickContract.TryCreate(PickContract.VersionCurrent, 1, -1, 0, 0, 1, 1,
            10, 20, 5, 3, 100, 200, 10, PickContract.RequiredFlags, PickJobLimits.Default,
            out _, out var reason);
        Assert(!created && reason == PickRejectReason.ProductIdInvalid,
            $"negative product id gave {reason}");
    }

    static void ProductIdZeroRejected()
    {
        bool created = PickContract.TryCreate(PickContract.VersionCurrent, 1, 0, 0, 0, 1, 1,
            0, 0, 0, 0, 0, 0, 0, PickContract.RequiredFlags, PickJobLimits.Default,
            out _, out var reason);
        Assert(!created && reason == PickRejectReason.ProductIdInvalid,
            $"product id 0 gave {reason}");
    }

    static void SeqZeroRejected()
    {
        bool created = PickContract.TryCreate(PickContract.VersionCurrent, 0, 1, 0, 0, 1, 1,
            0, 0, 0, 0, 0, 0, 0, PickContract.RequiredFlags, PickJobLimits.Default,
            out _, out var reason);
        Assert(!created && reason == PickRejectReason.SequenceNotIncreasing,
            $"seq 0 gave {reason}");
    }

    static void MissingFlagsRejected()
    {
        bool created = PickContract.TryCreate(PickContract.VersionCurrent, 1, 1, 0, 0, 1, 1,
            0, 0, 0, 0, 0, 0, 0, PickJobFlags.Fresh, PickJobLimits.Default,
            out _, out var reason);
        Assert(!created && reason == PickRejectReason.FlagsInvalid,
            $"flags without calibrated/encoder/slot gave {reason}");
    }

    static void ParseRejectsInvalidFields()
    {
        var zeroProduct = PickContract.ToWords(NewJob());
        zeroProduct[6] = 0;
        zeroProduct[PickContract.ChecksumIndex] =
            PickContract.ComputeChecksum(zeroProduct.AsSpan(0, PickContract.ChecksumIndex));
        Assert(!PickContract.TryParse(zeroProduct, PickJobLimits.Default, out _, out var productReason)
            && productReason == PickRejectReason.ProductIdInvalid,
            $"parsed product id 0 as {productReason}");

        var zeroSeq = PickContract.ToWords(NewJob());
        zeroSeq[12] = 0;
        zeroSeq[PickContract.ChecksumIndex] =
            PickContract.ComputeChecksum(zeroSeq.AsSpan(0, PickContract.ChecksumIndex));
        Assert(!PickContract.TryParse(zeroSeq, PickJobLimits.Default, out _, out var seqReason)
            && seqReason == PickRejectReason.SequenceNotIncreasing,
            $"parsed seq 0 as {seqReason}");

        var missingFlags = PickContract.ToWords(NewJob());
        missingFlags[11] = (ushort)(missingFlags[11] & 0xFF00);
        missingFlags[PickContract.ChecksumIndex] =
            PickContract.ComputeChecksum(missingFlags.AsSpan(0, PickContract.ChecksumIndex));
        Assert(!PickContract.TryParse(missingFlags, PickJobLimits.Default, out _, out var flagReason)
            && flagReason == PickRejectReason.FlagsInvalid,
            $"parsed empty flags as {flagReason}");
    }

    static void PickXBeyondLimitRejected()
    {
        bool created = PickContract.TryCreate(PickContract.VersionCurrent, 1, 1, 0, 0, 1, 1,
            1000.01, 0, 0, 0, 0, 0, 0, PickContract.RequiredFlags, PickJobLimits.Default,
            out _, out var reason);
        Assert(!created && reason == PickRejectReason.PoseOutOfRange,
            $"pick X beyond limit gave {reason}");
    }

    static void ThetaTooLargeRejected()
    {
        bool created = PickContract.TryCreate(PickContract.VersionCurrent, 1, 1, 0, 0, 1, 1,
            0, 0, 45.01, 0, 0, 0, 0, PickContract.RequiredFlags, PickJobLimits.Default,
            out _, out var reason);
        Assert(!created && reason == PickRejectReason.PoseOutOfRange,
            $"theta 45.01 gave {reason}");
    }

    static void PlaceOutOfRangeRejected()
    {
        bool created = PickContract.TryCreate(PickContract.VersionCurrent, 1, 1, 0, 0, 1, 1,
            0, 0, 0, 0, 2000.01, 0, 0, PickContract.RequiredFlags, PickJobLimits.Default,
            out _, out var reason);
        Assert(!created && reason == PickRejectReason.PlaceOutOfRange,
            $"place X beyond limit gave {reason}");
    }

    static void NegativePickAccepted()
    {
        bool created = PickContract.TryCreate(PickContract.VersionCurrent, 1, 1, 0, 0, 1, 1,
            -999.99, -999.99, -45.0, 0, 0, 0, 0, PickContract.RequiredFlags, PickJobLimits.Default,
            out var job, out var reason);
        Assert(created && job is not null && reason == PickRejectReason.None,
            $"negative pick within limit rejected: {reason}");
        Assert(job!.PickX01Um == -9999900, $"pick X unit was {job.PickX01Um}");
    }

    static void SlotBounds()
    {
        bool accepted = PickContract.TryCreate(PickContract.VersionCurrent, 1, 1, 0, 0, 1, 1,
            0, 0, 0, 65535, 0, 0, 0, PickContract.RequiredFlags, PickJobLimits.Default,
            out var job, out var acceptReason);
        Assert(accepted && job is not null && job.PlaceSlot == 65535,
            $"slot 65535 rejected: {acceptReason}");

        bool rejected = PickContract.TryCreate(PickContract.VersionCurrent, 1, 1, 0, 0, 1, 1,
            0, 0, 0, 65536, 0, 0, 0, PickContract.RequiredFlags, PickJobLimits.Default,
            out _, out var rejectReason);
        Assert(!rejected && rejectReason == PickRejectReason.SlotInvalid,
            $"slot 65536 gave {rejectReason}");
    }

    static void SequenceGate()
    {
        var gate = new PickSequenceGate();
        Assert(gate.TryAccept(1, out var first) && first == PickRejectReason.None,
            $"seq 1 rejected: {first}");
        Assert(gate.TryAccept(2, out var second) && second == PickRejectReason.None,
            $"seq 2 rejected: {second}");
        Assert(!gate.TryAccept(2, out var duplicate)
            && duplicate == PickRejectReason.SequenceNotIncreasing,
            $"duplicate seq 2 accepted ({duplicate})");
        Assert(!gate.TryAccept(1, out var older)
            && older == PickRejectReason.SequenceNotIncreasing,
            $"older seq 1 accepted ({older})");

        gate.Reset();
        Assert(gate.LastSeq == 0, $"Reset left LastSeq at {gate.LastSeq}");
        Assert(gate.TryAccept(1, out _), "Reset did not permit reuse of seq 1");
    }

    static void SequenceGateUpperBound()
    {
        var gate = new PickSequenceGate();
        Assert(!gate.TryAccept(0, out var zero) && zero == PickRejectReason.SequenceNotIncreasing && gate.LastSeq == 0,
            $"seq 0 gave {zero} with LastSeq {gate.LastSeq}");
        Assert(gate.TryAccept(65535, out var accepted) && accepted == PickRejectReason.None,
            $"seq 65535 rejected: {accepted}");
        Assert(!gate.TryAccept(65536, out var overflow) && overflow == PickRejectReason.SequenceNotIncreasing,
            $"seq 65536 accepted: {overflow}");
        Assert(gate.LastSeq == 65535, $"overflow changed LastSeq to {gate.LastSeq}");
        gate.Reset();
        Assert(gate.TryAccept(1, out _), "Reset did not permit seq 1");
    }

    static void Freshness()
    {
        const long now = 10_000;
        Assert(!PickFreshness.IsFresh(now - 301, now, 300, out var stale)
            && stale == PickRejectReason.FrameStale,
            $"age 301 gave {stale}");
        Assert(PickFreshness.IsFresh(now - 299, now, 300, out var fresh)
            && fresh == PickRejectReason.None,
            $"age 299 rejected: {fresh}");
        Assert(!PickFreshness.IsFresh(now + 1, now, 300, out var future)
            && future == PickRejectReason.FrameStale,
            $"future capture gave {future}");
        Assert(!PickFreshness.IsFresh(now, now, 0, out var zero)
            && zero == PickRejectReason.FrameStale,
            $"maxAge 0 gave {zero}");
    }

    static void ConveyorValidity()
    {
        var sample = new ConveyorSample(100, 0, true, false, false, 1000);
        const long now = 1000;

        Assert(ConveyorGate.IsValid(sample, now, 300, out var ok)
            && ok == PickRejectReason.None,
            $"fresh sample rejected: {ok}");

        var staleSample = sample with { SampledUnixMs = 699 };
        Assert(!ConveyorGate.IsValid(staleSample, now, 300, out var stale)
            && stale == PickRejectReason.EncoderInvalid,
            $"stale sample gave {stale}");

        var faultSample = sample with { Qd62Fault = true };
        Assert(!ConveyorGate.IsValid(faultSample, now, 300, out var fault)
            && fault == PickRejectReason.EncoderInvalid,
            $"fault sample gave {fault}");
        var notReady = sample with { Qd62Ready = false };
        Assert(!ConveyorGate.IsValid(notReady, now, 300, out var notReadyReason)
            && notReadyReason == PickRejectReason.EncoderInvalid,
            $"not-ready sample gave {notReadyReason}");

        var virtualSample = sample with { VirtualMode = true };
        Assert(!ConveyorGate.IsValid(virtualSample, now, 300, out var virtualReason)
            && virtualReason == PickRejectReason.EncoderInvalid,
            $"virtual sample gave {virtualReason}");

        const uint wrapCapture = 0xFFFFFF00u;
        Assert(PickFreshness.IsFreshWire(wrapCapture, 0xFFFFFF50, 300, out var wrapFresh)
            && wrapFresh == PickRejectReason.None,
            $"wrap age 80ms was rejected: {wrapFresh}");
        Assert(!PickFreshness.IsFreshWire(wrapCapture, 0x00000100, 300, out var wrapStale)
            && wrapStale == PickRejectReason.FrameStale,
            $"wrap age 512ms gave {wrapStale}");
    }

    static void Stationary()
    {
        var a = new ConveyorSample(100, 0, true, false, false, 1000);
        var same = new ConveyorSample(100, 0, true, false, false, 1000);
        var moved = new ConveyorSample(101, 0, true, false, false, 1000);

        Assert(ConveyorGate.IsStationary(a, same), "equal counts were not stationary");
        Assert(!ConveyorGate.IsStationary(a, moved), "differing counts were stationary");
    }

    static void PositionMm()
    {
        double mm = ConveyorGate.PositionMm(1440);
        Assert(Math.Abs(mm - 171.531) < 1e-9, $"PositionMm(1440) was {mm}");
    }

    static void Assert(bool condition, string message)
    {
        if (!condition) throw new Exception(message);
    }
}
