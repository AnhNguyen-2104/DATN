using System;
using System.IO;
using PlateVision50.Vision;

namespace PlateVision50.Tests;

/// <summary>
/// Offline tests for the moving-pick configuration and coordinator. No socket,
/// PLC, camera or file and no motion is touched; preparation is pure and the
/// runtime authorization is permanently false.
/// </summary>
public static class MovingPickTests
{
    const long NowMs = 2000;
    const long FreshCaptureMs = 1900;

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

        Run("MovingPick public wrapper rejects with RuntimeNotAuthorized", PublicWrapperRejectsRuntime);
        Run("MovingPick rejects NotArmed when Armed is false", NotArmedRejects);
        Run("MovingPick rejects CalibrationMissing when uncalibrated", UncalibratedRejects);
        Run("MovingPick rejects CorrelationMissing when unverified", CorrelationMissingRejects);
        Run("MovingPick rejects FrameStale for an old pose", StalePoseRejects);
        Run("MovingPick rejects EncoderInvalid for an old conveyor sample", StaleConveyorRejects);
        Run("MovingPick rejects EncoderInvalid when Qd62Fault is set", Qd62FaultRejects);
        Run("MovingPick rejects SequenceNotIncreasing for a duplicate sequence", DuplicateSequenceRejects);
        Run("MovingPick rejects TrayFull on a 1x1 tray", TrayFullRejects);
        Run("MovingPick accepts a happy path and reserves slot 0", HappyPathReserves);
        Run("MovingPick leaves the slot Free when the job is out of range", OutOfRangeReleasesSlot);
        Run("MovingPick reset refuses in flight and succeeds after ConfirmPlaced", ResetRefusesInFlight);
        Run("MovingPick config JSON round-trips and bad files fall back", JsonRoundTripAndFallback);
        Run("MovingPick disarmed default and runtime authorization stay false", DisarmedDefaults);
        Run("MovingPick epoch equals Tray.ResetEpoch before and after reset", EpochTracksResetEpoch);
        Run("MovingPick rejects before a SCARA epoch is observed", EpochUnverifiedRejects);
        Run("MovingPick rejects a mismatched SCARA epoch", EpochMismatchRejects);
        Run("MovingPick rejects out-of-range SCARA epochs", EpochOutOfRangeRejected);
        Run("MovingPick default epoch is 1 and observation/reset semantics stay coherent", DefaultEpochAndResetSemantics);
        Run("MovingPick rejects Sequence=65536 without advancing LastSeq", SequenceOverflowDoesNotAdvanceGate);
        Run("MovingPick rejects ProductId=65536 without consuming sequence", OversizedProductIdDoesNotConsumeSequence);

        return (passed, failed);
    }

    static MovingPickConfig MakeConfig(
        bool correlation = true,
        string calibratedBy = "tester",
        int trayRows = 4,
        int trayColumns = 8,
        int maxPoseAgeMs = 300,
        int maxEncoderAgeMs = 300)
    {
        if (!MovingPickConfig.TryCreate(
                maxPoseAgeMs,
                maxEncoderAgeMs,
                trayRows,
                trayColumns,
                0, 0,
                40, 40, 0,
                MovingPickTunables.Default,
                correlation,
                calibratedBy,
                calibratedBy.Length == 0 ? default : Utc(2026, 1, 1),
                out MovingPickConfig? config,
                out string error))
        {
            throw new Exception("config build failed: " + error);
        }
        return config!;
    }

    static MovingPickRequest Request(
        int sequence = 1,
        long capturedUnixMs = FreshCaptureMs,
        double pickXmm = 0,
        double pickYmm = 0,
        double pickThetaDeg = 0,
        int productId = 7) =>
        new(PickXmm: pickXmm, PickYmm: pickYmm, PickThetaDeg: pickThetaDeg,
            ProductId: productId, SourceTrackKey: 42, EncoderCountAtCapture: 123,
            CapturedUnixMs: capturedUnixMs, Sequence: sequence);

    static ConveyorSample Conveyor(long sampledUnixMs = NowMs, bool fault = false) =>
        new(100, 0, true, fault, false, sampledUnixMs);

    static void ObserveLocal(MovingPickCoordinator coordinator) =>
        coordinator.ObserveScaraEpoch(coordinator.Tray.ResetEpoch, out _);

    static DateTime Utc(int year, int month, int day) =>
        new DateTime(year, month, day, 0, 0, 0, DateTimeKind.Utc);

    static void PublicWrapperRejectsRuntime()
    {
        var coordinator = new MovingPickCoordinator(MakeConfig()) { Armed = true };
        var result = coordinator.TryPrepareJob(Request(), NowMs, Conveyor());
        Assert(result.Reason == PickRejectReason.RuntimeNotAuthorized,
            "expected RuntimeNotAuthorized, got " + result.Reason);
        Assert(!result.Accepted && result.Words is null, "rejected result must not carry words");
        Assert(result.Message == "runtime authorization is not granted",
            "message was " + result.Message);
    }

    static void NotArmedRejects()
    {
        var coordinator = new MovingPickCoordinator(MakeConfig());
        var result = coordinator.Prepare(Request(), NowMs, Conveyor(), runtimeAuthorized: true);
        Assert(result.Reason == PickRejectReason.NotArmed, "expected NotArmed, got " + result.Reason);
    }

    static void UncalibratedRejects()
    {
        var coordinator = new MovingPickCoordinator(MakeConfig(calibratedBy: "")) { Armed = true };
        var result = coordinator.Prepare(Request(), NowMs, Conveyor(), runtimeAuthorized: true);
        Assert(result.Reason == PickRejectReason.CalibrationMissing,
            "expected CalibrationMissing, got " + result.Reason);
    }

    static void CorrelationMissingRejects()
    {
        var coordinator = new MovingPickCoordinator(MakeConfig(correlation: false)) { Armed = true };
        var result = coordinator.Prepare(Request(), NowMs, Conveyor(), runtimeAuthorized: true);
        Assert(result.Reason == PickRejectReason.CorrelationMissing,
            "expected CorrelationMissing, got " + result.Reason);
    }

    static void StalePoseRejects()
    {
        var coordinator = new MovingPickCoordinator(MakeConfig()) { Armed = true };
        var result = coordinator.Prepare(Request(capturedUnixMs: 1000), 2000, Conveyor(), runtimeAuthorized: true);
        Assert(result.Reason == PickRejectReason.FrameStale, "expected FrameStale, got " + result.Reason);
    }

    static void StaleConveyorRejects()
    {
        var coordinator = new MovingPickCoordinator(MakeConfig()) { Armed = true };
        var result = coordinator.Prepare(Request(), NowMs, Conveyor(sampledUnixMs: 1000), runtimeAuthorized: true);
        Assert(result.Reason == PickRejectReason.EncoderInvalid, "expected EncoderInvalid, got " + result.Reason);
    }

    static void Qd62FaultRejects()
    {
        var coordinator = new MovingPickCoordinator(MakeConfig()) { Armed = true };
        var result = coordinator.Prepare(Request(), NowMs, Conveyor(fault: true), runtimeAuthorized: true);
        Assert(result.Reason == PickRejectReason.EncoderInvalid, "expected EncoderInvalid, got " + result.Reason);
    }

    static void DuplicateSequenceRejects()
    {
        var coordinator = new MovingPickCoordinator(MakeConfig()) { Armed = true };
        ObserveLocal(coordinator);
        var first = coordinator.Prepare(Request(sequence: 5), NowMs, Conveyor(), runtimeAuthorized: true);
        Assert(first.Accepted, "first job should be accepted: " + first.Reason);
        var second = coordinator.Prepare(Request(sequence: 5), NowMs, Conveyor(), runtimeAuthorized: true);
        Assert(second.Reason == PickRejectReason.SequenceNotIncreasing,
            "expected SequenceNotIncreasing, got " + second.Reason);
    }

    static void TrayFullRejects()
    {
        var coordinator = new MovingPickCoordinator(MakeConfig(trayRows: 1, trayColumns: 1)) { Armed = true };
        ObserveLocal(coordinator);
        var first = coordinator.Prepare(Request(sequence: 1), NowMs, Conveyor(), runtimeAuthorized: true);
        Assert(first.Accepted, "first job should be accepted: " + first.Reason);
        var second = coordinator.Prepare(Request(sequence: 2), NowMs, Conveyor(), runtimeAuthorized: true);
        Assert(second.Reason == PickRejectReason.TrayFull, "expected TrayFull, got " + second.Reason);
    }

    static void HappyPathReserves()
    {
        var coordinator = new MovingPickCoordinator(MakeConfig()) { Armed = true };
        ObserveLocal(coordinator);
        var result = coordinator.Prepare(Request(), NowMs, Conveyor(), runtimeAuthorized: true);
        Assert(result.Accepted, "expected acceptance: " + result.Reason);
        Assert(result.Reason == PickRejectReason.None, "accepted reason was " + result.Reason);
        Assert(result.Job is not null, "job is null");
        Assert(result.Words is not null && result.Words!.Length == PickContract.WordCount,
            "words count was " + (result.Words?.Length.ToString() ?? "null"));
        Assert(PickContract.WordCount == 24, "WordCount was " + PickContract.WordCount);
        Assert(result.Slot.Index == 0, "slot index was " + result.Slot.Index);
        Assert(coordinator.Tray.StateAt(0) == TraySlotState.Reserved,
            "slot should be Reserved, was " + coordinator.Tray.StateAt(0));
        Assert(coordinator.Tray.StateAt(0) != TraySlotState.Occupied, "Prepare must not mark Occupied");
        Assert(coordinator.ConfirmPlaced(0), "ConfirmPlaced failed");
        Assert(coordinator.Tray.StateAt(0) == TraySlotState.Occupied,
            "slot should be Occupied, was " + coordinator.Tray.StateAt(0));
        Assert(result.Message == "job prepared (not written)", "message was " + result.Message);
    }

    static void OutOfRangeReleasesSlot()
    {
        var coordinator = new MovingPickCoordinator(MakeConfig()) { Armed = true };
        ObserveLocal(coordinator);
        var result = coordinator.Prepare(Request(pickXmm: 5000), NowMs, Conveyor(), runtimeAuthorized: true);
        Assert(!result.Accepted, "out-of-range pick should be rejected");
        Assert(result.Reason == PickRejectReason.PoseOutOfRange, "reason was " + result.Reason);
        Assert(coordinator.Tray.StateAt(0) == TraySlotState.Free,
            "slot should be Free, was " + coordinator.Tray.StateAt(0));
        Assert(coordinator.Tray.ReservedCount == 0, "reserved count was " + coordinator.Tray.ReservedCount);
    }

    static void ResetRefusesInFlight()
    {
        var coordinator = new MovingPickCoordinator(MakeConfig()) { Armed = true };
        ObserveLocal(coordinator);
        var result = coordinator.Prepare(Request(), NowMs, Conveyor(), runtimeAuthorized: true);
        Assert(result.Accepted, "expected acceptance: " + result.Reason);

        Assert(!coordinator.TryResetTray(true, true, 2, out string reason), "reset should be refused in flight");
        Assert(reason == "job in flight", "reason was " + reason);

        Assert(coordinator.ConfirmPlaced(0), "ConfirmPlaced failed");
        Assert(coordinator.TryResetTray(true, true, 2, out string okReason), "reset should succeed: " + okReason);
        Assert(okReason.Length == 0, "success reason was " + okReason);
        Assert(coordinator.Tray.ResetEpoch == 2, "epoch should be the SCARA value, was " + coordinator.Tray.ResetEpoch);
        Assert(coordinator.Tray.StateAt(0) == TraySlotState.Free,
            "slot should be Free after reset, was " + coordinator.Tray.StateAt(0));
    }

    static void JsonRoundTripAndFallback()
    {
        string path = Path.Combine(Path.GetTempPath(), "moving-pick-test-" + Guid.NewGuid().ToString("N") + ".json");
        try
        {
            var config = MakeConfig();
            Assert(config.TrySave(out string saveError, path), "save failed: " + saveError);
            var loaded = MovingPickConfig.Load(path);
            Assert(loaded.IsCalibrated, "loaded config should be calibrated");
            Assert(loaded.MaxPoseAgeMs == config.MaxPoseAgeMs && loaded.MaxEncoderAgeMs == config.MaxEncoderAgeMs,
                "age limits did not round-trip");
            Assert(loaded.Tray.Rows == 4 && loaded.Tray.Columns == 8, "tray did not round-trip");
            Assert(loaded.Tunables == config.Tunables, "tunables did not round-trip");
            Assert(loaded.CorrelationVerified && loaded.CalibratedBy == "tester",
                "calibration record did not round-trip");

            File.WriteAllText(path, "{ not valid json");
            var invalidJson = MovingPickConfig.Load(path);
            Assert(invalidJson == MovingPickConfig.DisarmedDefault, "invalid JSON must load DisarmedDefault");

            File.WriteAllText(path, "{\"maxPoseAgeMs\":1,\"maxEncoderAgeMs\":1,\"calibratedBy\":\"x\",\"calibratedUtc\":\"2026-01-01T00:00:00Z\"}");
            var invalidValues = MovingPickConfig.Load(path);
            Assert(invalidValues == MovingPickConfig.DisarmedDefault,
                "invalid limits must load DisarmedDefault");
        }
        finally
        {
            if (File.Exists(path)) File.Delete(path);
        }
    }

    static void DisarmedDefaults()
    {
        Assert(!PickRuntimeAuthorization.Approved, "runtime authorization must stay false");
        Assert(!MovingPickConfig.DisarmedDefault.IsCalibrated, "DisarmedDefault must not be calibrated");
        Assert(MovingPickConfig.DisarmedDefault.MaxPoseAgeMs == 300, "default max pose age was " + MovingPickConfig.DisarmedDefault.MaxPoseAgeMs);
        Assert(MovingPickConfig.DisarmedDefault.MaxEncoderAgeMs == 300, "default max encoder age was " + MovingPickConfig.DisarmedDefault.MaxEncoderAgeMs);
        Assert(MovingPickConfig.DisarmedDefault.Tray.Rows == 4 && MovingPickConfig.DisarmedDefault.Tray.Columns == 8,
            "default tray was not 4x8");
        Assert(!MovingPickConfig.DisarmedDefault.CorrelationVerified, "default correlation must be false");
        Assert(MovingPickConfig.DisarmedDefault.CalibratedBy.Length == 0, "default calibratedBy must be empty");
    }

    static void EpochTracksResetEpoch()
    {
        var coordinator = new MovingPickCoordinator(MakeConfig()) { Armed = true };
        ObserveLocal(coordinator);

        int before = coordinator.Tray.ResetEpoch;
        var first = coordinator.Prepare(Request(sequence: 1), NowMs, Conveyor(), runtimeAuthorized: true);
        Assert(first.Accepted && first.Job is not null, "first job rejected: " + first.Reason);
        Assert(first.Job!.Epoch == before, $"job epoch {first.Job.Epoch} != tray epoch {before}");

        Assert(coordinator.ConfirmPlaced(0), "ConfirmPlaced failed");
        Assert(coordinator.TryResetTray(true, true, before + 1, out string reason), "reset failed: " + reason);
        int after = coordinator.Tray.ResetEpoch;
        Assert(after == before + 1, $"reset epoch {after} != {before + 1}");

        var second = coordinator.Prepare(Request(sequence: 2), NowMs, Conveyor(), runtimeAuthorized: true);
        Assert(second.Accepted && second.Job is not null, "second job rejected: " + second.Reason);
        Assert(second.Job!.Epoch == after, $"job epoch {second.Job.Epoch} != tray epoch {after}");
        Assert(second.Job.Epoch == coordinator.Tray.ResetEpoch, "job epoch must track Tray.ResetEpoch");
    }

    static void EpochUnverifiedRejects()
    {
        var coordinator = new MovingPickCoordinator(MakeConfig()) { Armed = true };
        var result = coordinator.Prepare(Request(), NowMs, Conveyor(), runtimeAuthorized: true);
        Assert(result.Reason == PickRejectReason.EpochUnverified,
            "expected EpochUnverified, got " + result.Reason);
    }

    static void EpochMismatchRejects()
    {
        var coordinator = new MovingPickCoordinator(MakeConfig()) { Armed = true };
        Assert(coordinator.ObserveScaraEpoch(2, out _) == PickRejectReason.EpochMismatch,
            "mismatched observation should report EpochMismatch");
        var result = coordinator.Prepare(Request(), NowMs, Conveyor(), runtimeAuthorized: true);
        Assert(result.Reason == PickRejectReason.EpochMismatch,
            "expected EpochMismatch, got " + result.Reason);
    }

    static void EpochOutOfRangeRejected()
    {
        var coordinator = new MovingPickCoordinator(MakeConfig()) { Armed = true };
        Assert(coordinator.ObserveScaraEpoch(0, out _) == PickRejectReason.EpochUnverified,
            "zero epoch accepted");
        Assert(coordinator.ObserveScaraEpoch(-1, out _) == PickRejectReason.EpochUnverified,
            "negative epoch accepted");
        Assert(coordinator.ObserveScaraEpoch(PickContract.MaxEpoch + 1, out _) == PickRejectReason.EpochUnverified,
            "oversize epoch accepted");
        Assert(coordinator.LastObservedScaraEpoch is null, "invalid observation must not be stored");
        Assert(!coordinator.TryResetTray(true, true, 0, out _), "zero epoch reset accepted");
        Assert(!coordinator.TryResetTray(true, true, PickContract.MaxEpoch + 1, out _), "oversize epoch reset accepted");
        Assert(coordinator.Tray.ResetEpoch == 1 && coordinator.LastObservedScaraEpoch is null,
            "invalid reset modified epoch state");

        Assert(coordinator.ObserveScaraEpoch(1, out _) == PickRejectReason.None, "epoch 1 observation failed");
        Assert(coordinator.ObserveScaraEpoch(0, out _) == PickRejectReason.EpochUnverified,
            "zero epoch after valid observation accepted");
        Assert(coordinator.LastObservedScaraEpoch == 1, "invalid observation overwrote LastObservedScaraEpoch");
        Assert(!coordinator.TryResetTray(true, true, 0, out _), "zero reset after valid observation accepted");
        Assert(coordinator.Tray.ResetEpoch == 1 && coordinator.LastObservedScaraEpoch == 1,
            "invalid reset overwrote valid epoch state");
    }

    static void DefaultEpochAndResetSemantics()
    {
        var coordinator = new MovingPickCoordinator(MakeConfig()) { Armed = true };
        Assert(coordinator.Tray.ResetEpoch == 1, "default tray epoch must be 1, was " + coordinator.Tray.ResetEpoch);
        Assert(coordinator.LastObservedScaraEpoch is null, "default LastObservedScaraEpoch must be null");

        Assert(coordinator.ObserveScaraEpoch(1, out var okReason) == PickRejectReason.None && okReason.Length == 0,
            "observing epoch 1 should match default tray epoch 1: " + okReason);
        Assert(coordinator.LastObservedScaraEpoch == 1, "observed epoch 1 must be stored");

        var first = coordinator.Prepare(Request(sequence: 5), NowMs, Conveyor(), runtimeAuthorized: true);
        Assert(first.Accepted, "first job should be accepted: " + first.Reason);
        Assert(first.Job!.Epoch == 1, "first job epoch must be 1, was " + first.Job.Epoch);
        Assert(coordinator.ConfirmPlaced(first.Slot.Index), "ConfirmPlaced failed");

        Assert(coordinator.ObserveScaraEpoch(2, out _) == PickRejectReason.EpochMismatch,
            "mismatched epoch 2 must report EpochMismatch");
        var blocked = coordinator.Prepare(Request(sequence: 6), NowMs, Conveyor(), runtimeAuthorized: true);
        Assert(!blocked.Accepted && blocked.Reason == PickRejectReason.EpochMismatch,
            "mismatched observation must keep blocking Prepare: " + blocked.Reason);

        Assert(!coordinator.TryResetTray(false, true, 2, out _), "failed reset must not succeed");
        Assert(coordinator.Sequence.LastSeq == 5, "failed reset must preserve sequence gate");

        Assert(coordinator.TryResetTray(true, true, 2, out var resetReason), "reset to epoch 2 failed: " + resetReason);
        Assert(coordinator.Tray.ResetEpoch == 2, "reset must apply authoritative epoch 2");
        Assert(coordinator.LastObservedScaraEpoch == 2, "reset must update LastObservedScaraEpoch to 2");
        Assert(coordinator.Sequence.LastSeq == 0, "successful reset must clear local sequence gate");

        var afterReset = coordinator.Prepare(Request(sequence: 1), NowMs, Conveyor(), runtimeAuthorized: true);
        Assert(afterReset.Accepted && afterReset.Job!.Epoch == 2,
            "job after reset should accept seq 1 with epoch 2: " + afterReset.Reason);

        Assert(coordinator.ConfirmPlaced(afterReset.Slot.Index), "ConfirmPlaced after reset failed");
        Assert(coordinator.TryResetTrayLocal(true, true, out var localReason), "local reset failed: " + localReason);
        Assert(coordinator.Tray.ResetEpoch == 3, "local reset must bump local epoch to 3");
        Assert(coordinator.Sequence.LastSeq == 0, "local reset must clear local sequence gate");
        Assert(coordinator.LastObservedScaraEpoch == 2, "local reset must not fake PLC epoch authority");
        var localBlocked = coordinator.Prepare(Request(sequence: 1), NowMs, Conveyor(), runtimeAuthorized: true);
        Assert(!localBlocked.Accepted && localBlocked.Reason == PickRejectReason.EpochMismatch,
            "local reset must leave observation mismatched so Prepare stays blocked: " + localBlocked.Reason);
    }

    static void SequenceOverflowDoesNotAdvanceGate()
    {
        var coordinator = new MovingPickCoordinator(MakeConfig()) { Armed = true };
        ObserveLocal(coordinator);

        var overflowFirst = coordinator.Prepare(Request(sequence: 65536), NowMs, Conveyor(), runtimeAuthorized: true);
        Assert(!overflowFirst.Accepted && overflowFirst.Reason == PickRejectReason.SequenceNotIncreasing,
            "expected SequenceNotIncreasing, got " + overflowFirst.Reason);
        Assert(coordinator.Sequence.LastSeq == 0, "overflow mutated LastSeq to " + coordinator.Sequence.LastSeq);

        var validFirst = coordinator.Prepare(Request(sequence: 1), NowMs, Conveyor(), runtimeAuthorized: true);
        Assert(validFirst.Accepted, "valid seq 1 should still be accepted after 65536 rejection: " + validFirst.Reason);
        Assert(coordinator.Sequence.LastSeq == 1, "LastSeq should be 1, was " + coordinator.Sequence.LastSeq);

        var overflowAfterValid = coordinator.Prepare(Request(sequence: 65536), NowMs, Conveyor(), runtimeAuthorized: true);
        Assert(!overflowAfterValid.Accepted && overflowAfterValid.Reason == PickRejectReason.SequenceNotIncreasing,
            "expected SequenceNotIncreasing after valid seq, got " + overflowAfterValid.Reason);
        Assert(coordinator.Sequence.LastSeq == 1, "overflow mutated LastSeq from 1 to " + coordinator.Sequence.LastSeq);

        var validSecond = coordinator.Prepare(Request(sequence: 2), NowMs, Conveyor(), runtimeAuthorized: true);
        Assert(validSecond.Accepted, "valid seq 2 should still be accepted: " + validSecond.Reason);
    }

    static void OversizedProductIdDoesNotConsumeSequence()
    {
        var coordinator = new MovingPickCoordinator(MakeConfig()) { Armed = true };
        ObserveLocal(coordinator);

        var bad = coordinator.Prepare(Request(sequence: 1, productId: 65536), NowMs, Conveyor(), runtimeAuthorized: true);
        Assert(!bad.Accepted && bad.Reason == PickRejectReason.ProductIdInvalid,
            "expected ProductIdInvalid, got " + bad.Reason);
        Assert(coordinator.Sequence.LastSeq == 0,
            "rejected ProductId=65536 consumed sequence gate: LastSeq=" + coordinator.Sequence.LastSeq);
        Assert(coordinator.Tray.ReservedCount == 0,
            "rejected ProductId=65536 left tray reservation: ReservedCount=" + coordinator.Tray.ReservedCount);

        var good = coordinator.Prepare(Request(sequence: 1, productId: 7), NowMs, Conveyor(), runtimeAuthorized: true);
        Assert(good.Accepted, "valid seq 1 after ProductId=65536 rejection failed: " + good.Reason);
    }

    static void Assert(bool condition, string message)
    {
        if (!condition) throw new Exception(message);
    }
}
