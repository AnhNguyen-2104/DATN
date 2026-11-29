using System;
using System.Collections.Generic;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Media;

namespace PlateVision50;

internal sealed class LineStatus
{
    public DateTime ReceivedUtc { get; init; }
    public IReadOnlyDictionary<string,bool> SymbolPresence { get; init; } = new Dictionary<string,bool>();
    public bool EstopOk { get; init; }
    public bool SystemEStopOk { get; init; }
    public bool ServoReady { get; init; }
    public bool GlobalStop { get; init; }
    public bool PlcQConnected { get; init; }
    public bool GantryBusy { get; init; }
    public bool GantryDone { get; init; }
    public bool GantryError { get; init; }
    public short GantryVertex { get; init; }
    public short GantryErrorCode { get; init; }
    public bool GantryPublisherEnabled { get; init; }
    public bool VisionBridgeVerified { get; init; }
    public short QueueCount { get; init; }
    public uint QueueHead { get; init; }
    public uint Accepted { get; init; }
    public uint Missed { get; init; }
    public double BeltSpeed { get; init; }
    public double BeltDistance { get; init; }
    public bool BeltRun { get; init; }
    public bool BeltRequest { get; init; }
    public double HzSet { get; init; }
    public double HzActualReference { get; init; }
    public double AoVoltsReference { get; init; }
    public ushort AoRaw { get; init; }
}

public partial class MainWindow
{
    private static SolidColorBrush DashBrush(string code) =>
        new((Color)ColorConverter.ConvertFromString(code));

    // TwinCAT/ADS has been removed from this build. No transport exists, so every
    // ADS-dependent label is pinned to explicit offline text and all controls that
    // could command the line are disabled. Nothing here claims ONLINE/DI OK/telemetry.
    private void InitDashboard()
    {
        DashControlArm.IsChecked=false;
        DashControlArm.IsEnabled=false;
        DashStartButton.IsEnabled=false;
        DashStopButton.IsEnabled=false;
        _=RefreshDashboardAsync();
    }

    private Task RefreshDashboardAsync()
    {
        DashControlArm.IsChecked=false;
        DashControlArm.IsEnabled=false;
        DashStartButton.IsEnabled=false;
        DashStopButton.IsEnabled=false;

        DashUpdated.Text="TWINCAT REMOVED / NO LIVE TELEMETRY";
        DashPlc.Text="NOT CONNECTED / TWINCAT REMOVED";
        DashPlc.Foreground=DashBrush("#FF978C");
        DashEStop.Text="NOT CONNECTED / TWINCAT REMOVED";
        DashEStop.Foreground=DashBrush("#FF978C");
        DashSpeed.Text="TWINCAT REMOVED";
        DashFrequency.Text="NOT CONNECTED";
        DashQueue.Text="—";
        DashQueueInfo.Text="TWINCAT REMOVED";
        DashBeltState.Text="NOT CONNECTED";
        DashBeltState.Foreground=DashBrush("#FF978C");
        DashDistance.Text="TWINCAT REMOVED";
        DashBeltMmS.Text="TWINCAT REMOVED";
        DashHzReal.Text="TWINCAT REMOVED";
        DashAnalog.Text="TWINCAT REMOVED";
        DashGantryPlc.Text="TWINCAT REMOVED";
        DashGantryState.Text="TWINCAT REMOVED — no live telemetry";
        DashGantryVertex.Text="TWINCAT REMOVED — no live telemetry";
        DashGantryStats.Text="TWINCAT REMOVED — no live telemetry";
        // Camera state is real local state, not PLC telemetry.
        DashCamera1.Text=(_directHik?.IsOpen==true||_sessions.Count>0?"Camera 1: LIVE"
                :"Camera 1: "+(_video!=null?"VIDEO TEST":"DISCONNECTED"))
            +(_trackingEnabled?" | DETECT ON":" | DETECT OFF");
        DashMachineMessage.Text="TWINCAT REMOVED — no live telemetry. Gantry and conveyor commands are disabled.";
        DashControlNote.Text="TWINCAT REMOVED — conveyor HMI control disabled.";

        CellGantryQuality.Text="TWINCAT REMOVED — no live telemetry";
        CellGantryLink.Text="PLC-Q: TWINCAT REMOVED";
        CellGantryCycle.Text="TWINCAT REMOVED — no live telemetry";
        CellGantryQueue.Text="FIFO: TWINCAT REMOVED";
        CellGantryVision.Text="Camera 1: TWINCAT REMOVED";
        CellConveyorQuality.Text="TWINCAT REMOVED — no live telemetry";
        CellConveyorRun.Text="TWINCAT REMOVED — no live telemetry";
        CellConveyorSpeed.Text="TWINCAT REMOVED — no live telemetry";
        CellConveyorDistance.Text="TWINCAT REMOVED — no live telemetry";
        CellConveyorHz.Text="TWINCAT REMOVED — no live telemetry";
        CellConveyorAo.Text="TWINCAT REMOVED — no live telemetry";

        UpdateStationOverviewPlc(null);
        return Task.CompletedTask;
    }

    private void DashCamera_Click(object sender,RoutedEventArgs e) => MainNavigation.SelectedIndex=1;

    private void DashArmChanged(object sender,RoutedEventArgs e)
    {
        DashControlArm.IsChecked=false;
        DashStartButton.IsEnabled=false;
        DashControlNote.Text="TWINCAT REMOVED — conveyor HMI control disabled.";
        UpdateControlSafetyBanner();
    }

    private void DashStart_Click(object sender,RoutedEventArgs e)
    {
        DashStartButton.IsEnabled=false;
        DashControlNote.Text="TWINCAT REMOVED — conveyor START is not available.";
    }

    private void DashStop_Click(object sender,RoutedEventArgs e)
    {
        DashStopButton.IsEnabled=false;
        DashControlNote.Text="TWINCAT REMOVED — conveyor STOP is not available.";
    }
}
