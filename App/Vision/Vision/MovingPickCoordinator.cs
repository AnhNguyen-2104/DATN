using System;

namespace PlateVision50.Vision;

/// <summary>
/// Caller-supplied request for one moving pick. <see cref="Sequence"/> is the
/// caller's monotonic job sequence; <see cref="CapturedUnixMs"/> follows the
/// same clock as the coordinator's <c>nowUnixMs</c> argument.
/// </summary>
public sealed record MovingPickRequest(
    int Sequence,
    double PickXmm,
    double PickYmm,
    double PickThetaDeg,
    int ProductId,
    int SourceTrackKey,
    int EncoderCountAtCapture,
    long CapturedUnixMs);

public sealed record MovingPickResult(
    bool Accepted,
    PickRejectReason Reason,
    PickJob? Job,
    TraySlot Slot,
    ushort[]? Words,
    string Message);

/// <summary>
/// Serializes request validation, tray reservation and pick-job encoding for a
/// moving pick. Preparation is pure: it never writes a bus, socket or file, and
/// it never marks a slot Occupied or reports a completed pick. Only an explicit
/// <see cref="ConfirmPlaced"/> can do that.
/// </summary>
public sealed class MovingPickCoordinator
{
    public MovingPickCoordinator(MovingPickConfig config)
    {
        Config = config ?? throw new ArgumentNullException(nameof(config));
        Tray = new ZigZagTrayAllocator(Config.Tray);
        Sequence = new PickSequenceGate();
    }

    public MovingPickConfig Config { get; }

    public ZigZagTrayAllocator Tray { get; }

    public PickSequenceGate Sequence { get; }

    /// <summary>
    /// Session-only operator arm. Default false. Setting it true cannot bypass
    /// <see cref="PickRuntimeAuthorization.Approved"/>.
    /// </summary>
    public bool Armed { get; set; }

    public MovingPickResult TryPrepareJob(
        in MovingPickRequest request,
        long nowUnixMs,
        in ConveyorSample conveyor) =>
        Prepare(request, nowUnixMs, conveyor, PickRuntimeAuthorization.Approved);

    internal MovingPickResult Prepare(
        in MovingPickRequest request,
        long nowUnixMs,
        in ConveyorSample conveyor,
        bool runtimeAuthorized)
    {
        if (!runtimeAuthorized)
        {
            return Reject(PickRejectReason.RuntimeNotAuthorized,
                "runtime authorization is not granted");
        }

        if (!Armed)
        {
            return Reject(PickRejectReason.NotArmed,
                "moving pick is not armed for this session");
        }

        if (!Config.IsCalibrated)
        {
            return Reject(PickRejectReason.CalibrationMissing,
                "moving-pick calibration is missing");
        }

        if (!Config.CorrelationVerified)
        {
            return Reject(PickRejectReason.CorrelationMissing,
                "camera-to-conveyor correlation is not verified");
        }

        if (!PickFreshness.IsFresh(request.CapturedUnixMs, nowUnixMs, Config.MaxPoseAgeMs, out _))
        {
            return Reject(PickRejectReason.FrameStale,
                "captured pose is stale");
        }

        if (!ConveyorGate.IsValid(conveyor, nowUnixMs, Config.MaxEncoderAgeMs, out _))
        {
            return Reject(PickRejectReason.EncoderInvalid,
                "conveyor encoder sample is invalid or stale");
        }

        if (!Sequence.TryAccept(request.Sequence, out _))
        {
            return Reject(PickRejectReason.SequenceNotIncreasing,
                "job sequence is not increasing");
        }

        if (!Tray.TryReserve(out TraySlot slot))
        {
            return Reject(PickRejectReason.TrayFull,
                "tray has no free slot");
        }

        int epoch = Tray.ResetEpoch;
        PickJobFlags flags = PickJobFlags.Fresh
            | PickJobFlags.Calibrated
            | PickJobFlags.EncoderValid
            | PickJobFlags.SlotValid;

        if (!PickContract.TryCreate(
                PickContract.VersionCurrent,
                request.Sequence,
                request.ProductId,
                request.SourceTrackKey,
                request.EncoderCountAtCapture,
                request.CapturedUnixMs,
                epoch,
                request.PickXmm,
                request.PickYmm,
                request.PickThetaDeg,
                slot.Index,
                slot.PlaceXmm,
                slot.PlaceYmm,
                slot.PlaceThetaDeg,
                flags,
                PickJobLimits.Default,
                out PickJob? job,
                out PickRejectReason reason))
        {
            Tray.Release(slot.Index);
            return new MovingPickResult(false, reason, null, default, null,
                "pick job rejected: " + reason);
        }

        ushort[] words = PickContract.ToWords(job!);
        return new MovingPickResult(true, PickRejectReason.None, job, slot, words,
            "job prepared (not written)");
    }

    public bool ConfirmPlaced(int slotIndex) => Tray.ConfirmPlaced(slotIndex);

    public bool ReleaseReservation(int slotIndex) => Tray.Release(slotIndex);

    public bool TryResetTray(bool conveyorIdle, bool pickIdle, out string reason) =>
        Tray.TryReset(conveyorIdle, pickIdle, out reason);

    static MovingPickResult Reject(PickRejectReason reason, string message) =>
        new(false, reason, null, default, null, message);
}
