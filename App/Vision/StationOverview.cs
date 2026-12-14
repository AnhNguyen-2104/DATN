using System;
using System.Linq;
using System.Windows;
using System.Windows.Controls;

namespace PlateVision50;

// Operator station overview. TwinCAT/ADS has been removed, so all PLC/I-O
// fields are explicit offline text; camera tracking remains real local data.
public partial class MainWindow
{
    private DateTime _stationLastFrameUtc = DateTime.MinValue;
    private readonly System.Collections.ObjectModel.ObservableCollection<string> _stationSensorEvents = new();

    private void StationFrameReceived()
    {
        _stationLastFrameUtc = DateTime.UtcNow;
        UpdateStationOverviewVision();
    }

    private void InitStationOverview()
    {
        // The existing ObservableCollection updates the event log when a product
        // crosses the image trigger; no duplicated tracking process.
        OverviewGantryLog.ItemsSource = _auditRows;
        OverviewSensorLog.ItemsSource = _stationSensorEvents;
        _stationSensorEvents.Insert(0, DateTime.Now.ToString("HH:mm:ss") + "  •  TWINCAT REMOVED / no live telemetry");
        UpdateStationOverviewVision();
        OverviewGlobalAuthority.Text = "TWINCAT REMOVED — no live telemetry; use the physical E-Stop circuit";
    }

    private void UpdateStationOverviewVision()
    {
        if (_closing) return;
        // Fixed mapping: Station 01 / Gantry = CAM 1, Station 02 / SCARA = CAM 2.
        bool still = _stillImageLoaded && Preview.Source != null;
        bool sourceVideo = _video != null || still;
        if (sourceVideo) SetStationImage(0, Preview.Source as System.Windows.Media.Imaging.BitmapSource);
        bool cam1Fresh = still ? true : sourceVideo
            ? Preview.Source != null && DateTime.UtcNow - _stationLastFrameUtc <= TimeSpan.FromSeconds(3)
            : CameraFresh(0);
        string source = still ? "STILL IMAGE" : sourceVideo ? "VIDEO TEST" : CameraSourceText(0);
        string freshness = still ? "IMAGE LOADED" : cam1Fresh ? "FRAME LIVE" : "NO FRAME / STALE";
        if (!sourceVideo && !cam1Fresh) SetStationImage(0, null);
        OverviewCam1Quality.Text = source + "  " + freshness +
            (_trackingEnabled ? "  TRACKING" : "  DETECT OFF");
        OverviewCam1Empty.Visibility = cam1Fresh ? Visibility.Collapsed : Visibility.Visible;

        // Camera coordinates belong to the most recently evaluated detection of CAM 1
        // (main view), never to an encoder-predicted robot target or a fake SCARA source.
        bool poseFromCam1 = sourceVideo || _viewCam == 0;
        bool validPose = cam1Fresh && poseFromCam1 && _trackingEnabled && _last.Found &&
            double.IsFinite(_lastBelt.Xmm) && double.IsFinite(_lastBelt.Ymm) &&
            double.IsFinite(_last.AngleDeg);
        string track = _overlayTrackIds.Count > 0
            ? string.Join(", ", _overlayTrackIds.Values.Distinct().OrderBy(x => x).Take(6))
            : "--";
        OverviewCam1Track.Text = validPose ? "Track ID: " + track : "Track ID: --";
        OverviewCam1Pose.Text = validPose
            ? $"X {_lastBelt.Xmm:F1}  Y {_lastBelt.Ymm:F1}  \u03B8 {_last.AngleDeg:F1}\u00B0"
            : "X --  Y --  \u03B8 --";
        StationCam1Status.Text = source + " | " + freshness + (_trackingEnabled ? " | DETECT ON" : " | DETECT OFF")
            + (sourceVideo ? " | No synchronized physical encoder" : "")
            + (!sourceVideo && _viewCam != 0 ? " | coordinates: select VIEW CAM 1" : "");
        StationCam1Coords.Text = validPose
            ? $"Track {track} | X {_lastBelt.Xmm:F2} mm | Y {_lastBelt.Ymm:F2} mm | \u03B8 {_last.AngleDeg:F2}\u00B0"
            : "Track -- | X -- / Y -- / \u03B8 --";

        // CAM 2 / Station 02: live view only; SCARA integration is not commissioned.
        bool cam2Fresh = !sourceVideo && CameraFresh(1);
        if (!sourceVideo && !cam2Fresh) SetStationImage(1, null);
        string cam2State = cam2Fresh ? "LIVE" : _cams[1] != null ? "NO FRAME" : "DISCONNECTED";
        OverviewCam2Quality.Text = CameraSourceText(1) + "  " + (cam2Fresh ? "FRAME LIVE" : "NO FRAME / STALE");
        OverviewCam2Empty.Visibility = cam2Fresh ? Visibility.Collapsed : Visibility.Visible;
        OverviewCam2Io.Text = "CAMERA 2  |  " + cam2State;
        ScaraCam2Status.Text = "Camera 2: " + cam2State
            + (_cams[1] != null ? "  (" + _cams[1]!.CameraIp + ", view only - SCARA not integrated)" : "");
        ScaraCam2Empty.Visibility = OverviewCam2Empty.Visibility;
        if (_events.Count > 0)
            OverviewRecentEvent.Text = "CAMERA / " + _events[0];
    }

    private void UpdateStationOverviewIoIndicators(LineStatus? status)
    {
        // No ADS transport exists; every indicator states offline explicitly.
        void Pin(System.Windows.Controls.TextBlock element, string label)
        {
            element.Text = label + "  |  TWINCAT REMOVED";
            element.Foreground = DashBrush("#E4C47A");
        }
        Pin(OverviewIoEstop,"ST-1228 DI0 AUX");
        Pin(OverviewIoServo,"SERVO READY");
        Pin(OverviewIoPlcQ,"PLC-Q LINK");
        Pin(OverviewIoGantryBusy,"GANTRY BUSY");
        Pin(OverviewIoGantryAlarm,"GANTRY ALARM");
        Pin(OverviewIoVision,"VISION BRIDGE");
        Pin(OverviewIoBeltDO,"ST-2318 DO0");
        Pin(OverviewIoMd200Cmd,"MD200 START REQ");
        Pin(OverviewIoEncoder,"ST-5114 ENCODER");
        OverviewIoAo.Text="ST-4424 AO1  |  TWINCAT REMOVED";
        OverviewIoAo.Foreground=DashBrush("#E4C47A");
    }

    private void UpdateStationOverviewPlc(LineStatus? status)
    {
        UpdateStationOverviewIoIndicators(status);
        OverviewSensors.Text = "TWINCAT REMOVED — no live telemetry; machine safety is unverified.";
        OverviewGantrySensors.Text = "PLC-Q / Gantry / Encoder: TWINCAT REMOVED";
        OverviewGlobalAuthority.Text = "TWINCAT REMOVED — no live telemetry; global START/STOP not commissioned";
        UpdateStationOverviewVision();
    }

    private void DashGlobalCommand_Click(object sender, RoutedEventArgs e)
    {
        var action = (sender as Button)?.Tag?.ToString() ?? "UNKNOWN";
        string details = action switch
        {
            "START" => "GLOBAL START is not connected: TwinCAT/ADS has been removed. A commissioned MC/PLC handshake and validated interlocks are required for Gantry, SCARA, conveyor and the physical emergency stop. NO COMMAND WAS SENT.",
            "STOP" => "GLOBAL STOP requires a validated MC/PLC sequence, robot cancellation and conveyor stop acknowledgement. No commissioned global stop exists. NO COMMAND WAS SENT.",
            "ESTOP" => "THIS IS NOT AN EMERGENCY-STOP CONTROL. In danger, use the PHYSICAL E-STOP button on the machine. This UI cannot remove hazardous energy.",
            _ => "No command."
        };
        var stamp = DateTime.Now.ToString("HH:mm:ss");
        OverviewRecentEvent.Text = $"{stamp} · HMI REQUEST {action}: NOT SENT";
        MessageBox.Show(details, "DATN / Global Command Information",
            MessageBoxButton.OK, MessageBoxImage.Warning);
    }

    private void DashOpenGantry_Click(object sender, RoutedEventArgs e) =>
        MainNavigation.SelectedItem = GantryDetailTab;
    private void DashOpenScara_Click(object sender, RoutedEventArgs e) =>
        MainNavigation.SelectedItem = ScaraDetailTab;
    private void DashOpenConveyor_Click(object sender, RoutedEventArgs e) =>
        MainNavigation.SelectedItem = ConveyorDetailTab;

    private void StationVisionStart_Click(object sender, RoutedEventArgs e)
    {
        StartTracking_Click(sender, e);
        UpdateStationOverviewVision();
    }

    private void StationVisionStop_Click(object sender, RoutedEventArgs e)
    {
        StopTracking_Click(sender, e);
        UpdateStationOverviewVision();
    }
}
