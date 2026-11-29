using System;
using System.Linq;

namespace PlateVision50.Vision;

/// <summary>
/// Central capability registry controlling access to physical hardware,
/// ADS sockets, camera discovery, and production motion commands.
/// Ensures that --offline-calibration strictly inhibits all hardware access
/// at capability level.
/// </summary>
public static class AppHardwareCapabilities
{
    public const string OfflineCalibrationArg = "--offline-calibration";
    public const string ProductionMutexName = @"Local\DATN_AML_LINE_CONTROL_UI";
    public const string OfflineMutexName = @"Local\DATN_AML_CALIBRATION_OFFLINE";

    private static bool _isOfflineCalibration;

    public static bool IsOfflineCalibration => _isOfflineCalibration;

    public static bool AllowAdsPolling => !_isOfflineCalibration;
    public static bool AllowAdsWrites => !_isOfflineCalibration;
    public static bool AllowCameraHardware => !_isOfflineCalibration;
    public static bool AllowHardwareMotion => !_isOfflineCalibration;

    public static string MutexName => _isOfflineCalibration ? OfflineMutexName : ProductionMutexName;

    public static void Initialize(string[] args)
    {
        if (args != null && args.Any(a => string.Equals(a, OfflineCalibrationArg, StringComparison.OrdinalIgnoreCase)))
        {
            _isOfflineCalibration = true;
            // Immediate safety gate disarm
            LineMailboxProtocol.ProductionCommandSourceApproved = false;
        }
    }

    internal static void SetOfflineModeForTesting(bool isOffline)
    {
        _isOfflineCalibration = isOffline;
        if (isOffline)
        {
            LineMailboxProtocol.ProductionCommandSourceApproved = false;
        }
    }
}
