using System;

namespace PlateVision50.Vision;

/// <summary>
/// Pure fail-closed rules for the two-camera WPF view.
/// CAM 1 (Station 01 / Gantry) is the only local tracking source; CAM 2 (Station 02 / SCARA)
/// is view-only until a separate detector contract and calibration exist.
/// </summary>
public static class CameraViewPolicy
{
    public const int CameraCount = 2;
    public const int GantryCameraIndex = 0;
    public const int ScaraCameraIndex = 1;
    public const double StaleSeconds = 3.0;

    public static bool IsFresh(bool open, long frameNumber, DateTime lastFrameUtc, DateTime nowUtc, double staleSeconds = StaleSeconds)
    {
        if (!open || frameNumber <= 0 || lastFrameUtc == default) return false;
        TimeSpan age = nowUtc - lastFrameUtc;
        return age >= TimeSpan.Zero && age <= TimeSpan.FromSeconds(staleSeconds);
    }

    public static bool CanStartTracking(bool videoOpen, int viewCameraIndex, bool cam1Open, bool cam1Fresh) =>
        videoOpen || (viewCameraIndex == GantryCameraIndex && cam1Open && cam1Fresh);

    public static bool ShouldRunDetection(bool videoOpen, int viewCameraIndex, bool trackingEnabled, int cameraIndex, bool cameraFresh) =>
        !videoOpen && trackingEnabled && cameraIndex == GantryCameraIndex &&
        viewCameraIndex == GantryCameraIndex && cameraFresh;

    public static bool ShouldShowSecondary(int cameraIndex, int viewCameraIndex, bool camOpen, bool camFresh) =>
        cameraIndex != viewCameraIndex && camOpen && camFresh;

    public static int ResolveViewAfterConnect(int requestedView, bool[] camOpen)
    {
        if (requestedView >= 0 && requestedView < camOpen.Length && camOpen[requestedView]) return requestedView;
        for (int i = 0; i < camOpen.Length; i++)
            if (camOpen[i]) return i;
        return requestedView;
    }
}
