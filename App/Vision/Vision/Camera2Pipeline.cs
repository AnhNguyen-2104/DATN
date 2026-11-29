using System;
using OpenCvSharp;
using PlateVision50.Trigger;

namespace PlateVision50.Vision;

public sealed record Camera2ProcessingResult(
    bool Processed,
    bool Calibrated,
    bool PlateDetected,
    int? TrackId,
    string SourceTrackKey,
    PlateResult Detection,
    BeltCoordinate? BeltPose,
    TrackedWorkpiecePose? WorkpiecePose,
    TrayAllocationResult? Allocation,
    string StatusText);

public static class Camera2Pipeline
{
    public const string DefaultTrackerKeyPrefix = "CAM2";

    public static string BuildTrackerKey(string? deviceKeyOrIp)
    {
        string identifier = string.IsNullOrWhiteSpace(deviceKeyOrIp) ? "manual" : deviceKeyOrIp.Trim();
        return $"{DefaultTrackerKeyPrefix}/{identifier}";
    }

    public static bool IsCalibrationValid(VisionOptions? opt)
    {
        if (opt == null) return false;
        if (!double.IsFinite(opt.FixedMmPerPixel) || opt.FixedMmPerPixel <= 0) return false;
        if (!double.IsFinite(opt.HolePitchMm) || opt.HolePitchMm <= 0) return false;
        if (!double.IsFinite(opt.PlateSizeMm) || opt.PlateSizeMm <= 0) return false;
        if (!double.IsFinite(opt.OriginPxX)) return false;
        if (!double.IsFinite(opt.OriginPxY)) return false;
        if (!double.IsFinite(opt.OffsetXmm) || !double.IsFinite(opt.OffsetYmm)) return false;
        return true;
    }

    public static bool TryCreateCalibrationOptions(
        double fixedMmPerPixel,
        double originPxX,
        double originPxY,
        double offsetXmm,
        double offsetYmm,
        double holePitchMm,
        double plateSizeMm,
        out VisionOptions? options,
        out string error)
    {
        options = null;
        error = "";
        if (!double.IsFinite(fixedMmPerPixel) || fixedMmPerPixel <= 0 || fixedMmPerPixel > 2.0)
        {
            error = "fixedMmPerPixel must be finite and positive in range (0..2.0]";
            return false;
        }
        if (!double.IsFinite(holePitchMm) || holePitchMm <= 0)
        {
            error = "holePitchMm must be finite and strictly positive";
            return false;
        }
        if (!double.IsFinite(plateSizeMm) || plateSizeMm <= 0)
        {
            error = "plateSizeMm must be finite and strictly positive";
            return false;
        }
        if (!double.IsFinite(originPxX))
        {
            error = "originPxX must be finite (explicit origin required; no auto default)";
            return false;
        }
        if (!double.IsFinite(originPxY))
        {
            error = "originPxY must be finite (explicit origin required; no auto default)";
            return false;
        }
        if (!double.IsFinite(offsetXmm) || !double.IsFinite(offsetYmm))
        {
            error = "offsets must be finite";
            return false;
        }

        options = new VisionOptions
        {
            FixedMmPerPixel = fixedMmPerPixel,
            OriginPxX = originPxX,
            OriginPxY = originPxY,
            OffsetXmm = offsetXmm,
            OffsetYmm = offsetYmm,
            HolePitchMm = holePitchMm,
            PlateSizeMm = plateSizeMm
        };
        return true;
    }

    public static bool TryCreateTrayLayoutConfig(
        int rows,
        int columns,
        double pitchX_mm,
        double pitchY_mm,
        double originX_mm,
        double originY_mm,
        double trayAngleDeg,
        TrayWorkspaceBounds workspace,
        out TrayLayoutConfig? layout,
        out string error)
    {
        layout = null;
        error = "";
        try
        {
            layout = new TrayLayoutConfig(rows, columns, pitchX_mm, pitchY_mm, originX_mm, originY_mm, trayAngleDeg, workspace);
            return true;
        }
        catch (Exception ex)
        {
            error = ex.Message;
            return false;
        }
    }

    public static bool TryApplyOfflineConfig(
        ref VisionOptions currentOptions,
        ref OfflineTrayAllocator? currentAllocator,
        VisionOptions? newOptions,
        TrayLayoutConfig? newTrayConfig,
        out string error)
    {
        error = "";
        if (newOptions == null || !IsCalibrationValid(newOptions))
        {
            error = "CAM2 calibration invalid: explicit positive scale and finite dimensions required.";
            return false;
        }
        if (newTrayConfig == null)
        {
            error = "CAM2 offline tray layout configuration is required (no null tray layout permitted).";
            return false;
        }

        // Construct candidate allocator first in local variable; an exception here aborts before mutating state
        OfflineTrayAllocator newAllocator;
        try
        {
            newAllocator = new OfflineTrayAllocator(newTrayConfig);
        }
        catch (Exception ex)
        {
            error = "Failed to construct tray allocator: " + ex.Message;
            return false;
        }

        // Construct candidate options in local variable
        var candidateOptions = new VisionOptions
        {
            FixedMmPerPixel = newOptions.FixedMmPerPixel,
            PlateSizeMm = newOptions.PlateSizeMm,
            HolePitchMm = newOptions.HolePitchMm,
            OriginPxX = newOptions.OriginPxX,
            OriginPxY = newOptions.OriginPxY,
            OffsetXmm = newOptions.OffsetXmm,
            OffsetYmm = newOptions.OffsetYmm,
            ThresholdMode = newOptions.ThresholdMode
        };

        // All validations and constructions succeeded: atomically commit both in one step
        currentOptions = candidateOptions;
        currentAllocator = newAllocator;
        return true;
    }

    public static bool TryCreateAndApplyOfflineConfig(
        ref VisionOptions currentOptions,
        ref OfflineTrayAllocator? currentAllocator,
        double fixedMmPerPixel,
        double originPxX,
        double originPxY,
        double offsetXmm,
        double offsetYmm,
        double holePitchMm,
        double plateSizeMm,
        int rows,
        int columns,
        double pitchX_mm,
        double pitchY_mm,
        double originX_mm,
        double originY_mm,
        double trayAngleDeg,
        TrayWorkspaceBounds workspace,
        out string error)
    {
        error = "";
        if (!TryCreateCalibrationOptions(fixedMmPerPixel, originPxX, originPxY, offsetXmm, offsetYmm, holePitchMm, plateSizeMm, out var candidateOpt, out error))
        {
            return false;
        }

        if (!TryCreateTrayLayoutConfig(rows, columns, pitchX_mm, pitchY_mm, originX_mm, originY_mm, trayAngleDeg, workspace, out var candidateTray, out error))
        {
            return false;
        }

        // Delegate to atomic apply helper - leaves currentOptions and currentAllocator untouched on failure
        return TryApplyOfflineConfig(ref currentOptions, ref currentAllocator, candidateOpt, candidateTray, out error);
    }

    public static Camera2ProcessingResult ProcessFrame(
        Mat image,
        string trackerKey,
        VisionOptions? calibration,
        BeltDirection direction,
        MidlineTracker tracker,
        OfflineTrayAllocator? trayAllocator = null,
        double encoderMm = 0.0)
    {
        if (!IsCalibrationValid(calibration))
        {
            // Fail closed: display and audit NO pose
            return new Camera2ProcessingResult(
                Processed: false,
                Calibrated: false,
                PlateDetected: false,
                TrackId: null,
                SourceTrackKey: trackerKey,
                Detection: PlateResult.None("CAM2 uncalibrated: fail closed"),
                BeltPose: null,
                WorkpiecePose: null,
                Allocation: null,
                StatusText: "CAM 2 · UNCALIBRATED (FAIL CLOSED)");
        }

        if (image == null || image.Empty())
        {
            return new Camera2ProcessingResult(
                Processed: false,
                Calibrated: true,
                PlateDetected: false,
                TrackId: null,
                SourceTrackKey: trackerKey,
                Detection: PlateResult.None("Empty image"),
                BeltPose: null,
                WorkpiecePose: null,
                Allocation: null,
                StatusText: "CAM 2 · EMPTY FRAME");
        }

        var detections = PlateDetector.AnalyzeAll(image, calibration!);
        var tracks = tracker.Update(trackerKey, detections, image.Width, image.Height, out var triggered);

        int mainIndex = 0;
        for (int i = 0; i < tracks.Count; i++)
        {
            if (tracks[i].Crossed) { mainIndex = i; break; }
        }

        bool found = detections.Count > mainIndex && detections[mainIndex].Found;
        var detection = found ? detections[mainIndex] : PlateResult.None("No square in view");
        int? trackId = tracks.Count > mainIndex ? tracks[mainIndex].ProductId : null;

        BeltCoordinate? beltPose = null;
        TrackedWorkpiecePose? workpiecePose = null;
        TrayAllocationResult? allocation = null;

        if (found)
        {
            beltPose = BeltCoordinates.FromDetection(detection, calibration!, image.Width, image.Height, direction);
            workpiecePose = BeltCoordinates.CreateTrackedPose(
                trackId ?? 1,
                trackerKey,
                detection,
                calibration!,
                image.Width,
                image.Height,
                direction,
                encoderMm);
        }

        // Trigger crossing allocation into offline tray
        if (triggered.Count > 0 && trayAllocator != null)
        {
            foreach (var ev in triggered)
            {
                var trigPose = BeltCoordinates.CreateTrackedPose(
                    ev.ProductId,
                    ev.Source,
                    ev.Pose,
                    calibration!,
                    image.Width,
                    image.Height,
                    direction,
                    encoderMm,
                    ev.UtcAtCrossing);

                allocation = trayAllocator.Allocate(trigPose);
            }
        }

        return new Camera2ProcessingResult(
            Processed: true,
            Calibrated: true,
            PlateDetected: found,
            TrackId: trackId,
            SourceTrackKey: trackerKey,
            Detection: detection,
            BeltPose: beltPose,
            WorkpiecePose: workpiecePose,
            Allocation: allocation,
            StatusText: found ? $"DETECTED (ID {trackId})" : "NO PLATE");
    }
}
