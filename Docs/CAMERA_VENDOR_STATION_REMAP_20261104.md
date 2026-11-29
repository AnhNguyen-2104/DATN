# CAMERA VENDOR STATION REMAPPING — 2026-11-04

## 1. Request & Scope Summary
User explicit instruction:
- **Station 01 camera = Basler USB** (USB only; do not expose or imply Basler GigE).
- **Station 02 camera = Hikrobot GigE** (preserve direct IP/NIC connect and uncommissioned SCARA safety).
- Preserve Settings-only camera configuration UI.
- Preserve Station 02 SCARA robot reserved/uncommissioned state (no PLC symbols mapped, robot controls disabled, no motion commands).
- No ADS / PLC / motion logic changes.
- Do not alter Windows NICs, physical camera hardware IPs, MVS installation, TwinCAT configuration, or runtime `%LOCALAPPDATA%\PlateVision50_V2\camera_slots.json`.

## 2. Basler USB Architecture & Policy
- **Transport**: Station 01 defaults and migrates strictly to `CameraTransportMode.Usb`.
- **SDK Wrapper**: Dispatches via `UnifiedCameraService` and pylon .NET bindings (`CameraTransportType.Usb` / `DeviceType.Usb` / `BaslerGenTlU3vDeviceClass`).
- **No IP/NIC Addressing**: A USB camera has no IPv4 address or NIC adapter. Slot 1 normalizes `Ip` and `Nic` to empty strings, preventing false claims on any network adapter or IP address.
- **Settings Device Selector**:
  - Added `SettingsS1DeviceBox` ComboBox in `SettingsStation1Tab` bound to scanned Basler USB devices (`DisplayMemberPath="Display"`).
  - Selecting a device immediately updates `_cam1.Model.Selected`, enables `CONNECT`, and persists via `SaveSlot(1)`.
  - While streaming (`IsOpen`), `SettingsS1DeviceBox` is disabled (`IsEnabled = !open`) to prevent switching devices mid-stream.
  - Legacy `SettingsS1CamIpBox` and `SettingsS1HostIpBox` remain present in the visual tree with `Visibility="Collapsed"` to satisfy existing bindings and assertions.
- **Strict USB Filtering**:
  - `StationCameraController.Scan(mode)` for slot 1 enumerates `BaslerSdk.CameraTransportType.Usb` with label `"USB"`.
  - Discovered devices for slot 1 are filtered to `d.Transport == "USB"`.
  - `Connect` strictly rejects non-USB devices for Station 01.
  - Legacy `ScanCameras_Click` calls `_cam1.Scan(CameraTransportMode.Usb)`.
  - Legacy `ConnectCameraIp_Click` explicitly rejects IP connect for Station 01 with operator guidance to use Settings SCAN USB.
  - Legacy `CameraIpBox` and `HostIpBox` are preserved with `"N/A (USB)"` text upon USB connect instead of empty strings.

## 3. Station Configuration & Migration Rules
- **Station 01 (Gantry inspection)**:
  - Default vendor: `Basler`.
  - Default transport: `Usb`.
  - Persistence migration: Legacy, null, blank, and incompatible vendor values migrate to `Basler`; modes migrate strictly to `Usb`.
  - Normalization: Preserves valid Basler device keys (e.g. `BASLER|...`); clears incompatible Hikrobot keys. Clears IP and NIC to empty string (USB cameras do not use IP).
  - Scan: Calls `EnumerateBasler` with pylon SDK for `Usb` transport only.
  - Connect: Rejects non-Basler and non-USB devices. Dispatches via `UnifiedCameraService` using genuine pylon device index.

- **Station 02 (SCARA inspection)**:
  - Default vendor: `Hikrobot`.
  - Default transport: `Ip` (GigE).
  - Persistence migration: Legacy, null, blank, and incompatible vendor values migrate to `Hikrobot`; modes migrate to `Ip`.
  - Normalization: Preserves valid Hikrobot device keys (e.g. `HIKROBOT|...`); clears incompatible Basler keys. Synthesizes `HIKVISION|IP:<address>` key for valid manual IP addresses without a scan.
  - Save Key Resolution: When `selectedDevice is null` and input IP equals persisted IP, preserves compatible genuine device key (e.g. `HIKROBOT|J95682667`); only synthesizes `HIKVISION|IP:<address>` when no compatible key exists.
  - Scan: Calls `EnumerateHik` and read-only `DiscoverGvcp` on the camera NIC.
  - Connect: Supports both scanned Hikrobot devices and direct manual IP/NIC connect via `HikDirectIpCamera`.
  - Safety Isolation: SCARA controls remain disabled with no PLC writes.

## 4. UI Adjustments in WPF Application
- `CAMERA SDK & TRANSPORT MATRIX`:
  - `Basler USB3 Vision`: SUPPORTED (Station 01 pylon 8.1 x64 / USB3 GenTL).
  - `Basler GigE Vision`: NOT IN USE (Station 01 is Basler USB only; GigE not in use).
  - `Hikrobot GigE Vision`: SUPPORTED (Station 02 MVS GigE native direct / GVCP).
- Settings Station 01 Tab:
  - Labeled `BASLER USB CAMERA · STATION 01 (GANTRY)`.
  - Truthful scan requirement explained: `SCAN USB enumerates connected Basler USB cameras via pylon SDK. Select scanned USB camera and CONNECT (no IP/NIC required).`
  - Scan button labeled `SCAN USB`.
  - Connect button tooltips updated for Basler USB.
  - Device selector: `SettingsS1DeviceBox` ComboBox for selecting discovered Basler USB cameras.
  - Transport mode displays `USB 3.0 Vision (Basler pylon SDK)`.
  - IP and Host NIC textboxes collapsed for USB mode.
- Settings Station 02 Tab:
  - Labeled `HIKROBOT GigE CAMERA · STATION 02 (SCARA)`.
  - Preserves manual Camera 2 IP and Host NIC entry with direct `CONNECT`.
  - SCARA robot controls remain excluded / `NO COMMANDS PERMITTED` / `UNMAPPED · no validated PLC symbols`.

## 5. Station 02 Connection Path Audit & Blocker Investigation
An inspection of the Station 02 connection path and local network adapters revealed the following:
1. **Physical Link Status**:
   - `Ethernet 3` (configured with IP `192.168.100.1/24`) has physical status `Disconnected` (LinkSpeed 0 bps).
   - `Ethernet 4` (configured with IP `192.168.100.113/24`) has physical status `Up` (LinkSpeed 1 Gbps).
2. **Subnet Conflict / Routing Ambiguity**:
   - Both `Ethernet 3` and `Ethernet 4` are configured on the exact same `/24` subnet: `192.168.100.0/24`.
   - In Windows networking, when two adapters share the same subnet, traffic is directed via interface routing metrics. Because `Ethernet 3` has no physical carrier link (disconnected), any UDP/IP communication bound to `Ethernet 3` fails or times out.
3. **NIC Auto-Resolution Behavior**:
   - `CameraTransportPolicy.ResolveCameraNic` checks `OperationalStatus == Up`. Because `Ethernet 3` is disconnected, auto-resolution skips `Ethernet 3` and selects `Ethernet 4` (`192.168.100.113`), which is the Station 01 network, not the Station 02 camera network.
   - If the operator enters `192.168.100.1` explicitly in Host NIC, `GvcpDiscovery` binds to `192.168.100.1`, but the interface has no link (cable unplugged / camera powered off / plugged into wrong port), resulting in no GVCP ACK response and connection failure.
4. **Conclusion**:
   - There is no software bug in `HikDirectIpCamera.cs` or `StationCameraController.Connect`.
   - The Station 02 blocker is physical/network: `Ethernet 3` has no physical carrier link (`Disconnected`), and both adapters share `192.168.100.x/24`. Restoring physical link on Ethernet 3 (or verifying cabling/power to Hikrobot camera `192.168.100.3`) is required for Station 02 GigE communication.

## 6. Files Changed
1. `App/Vision/Vision/CameraSlotModel.cs`:
   - Updated `DefaultMode(1)` to `CameraTransportMode.Usb`, `DefaultMode(2)` to `CameraTransportMode.Ip`.
   - Updated `MigrateMode` to strictly return `Usb` for slot 1.
   - Updated `NormalizeSlot` for slot 1 Basler to clear `Ip` and `Nic` (USB cameras do not use IP).
   - Updated `ResolveKeyForSave` for Basler to clear `Ip` and `Nic` and preserve key.
   - Updated `ResolveKeyForSave` for Hikrobot slot 2 to preserve compatible genuine key when input IP matches persisted IP, only synthesizing `HIKVISION|IP:` when no genuine key exists or IP changed.
2. `App/Vision/Vision/StationCameraController.cs`:
   - Updated `Scan` for slot 1 to enumerate only `BaslerSdk.CameraTransportType.Usb`.
   - Filtered slot 1 devices to strictly `Transport == "USB"`.
   - Added check in `Connect` to reject non-USB devices for slot 1.
3. `App/Vision/MainWindow.xaml`:
   - Updated Camera SDK matrix: Basler USB3 Vision SUPPORTED, Basler GigE Vision NOT IN USE.
   - Updated Station 01 Settings tab: header, scan button `SCAN USB`, informative USB mode boxes, collapsed IP/NIC boxes, added `SettingsS1DeviceBox` ComboBox.
   - Updated legacy diagnostic bar tooltips and labels to reflect Station 01 Basler USB policy.
4. `App/Vision/MainWindow.xaml.cs`:
   - Wired `SettingsS1DeviceBox` in `BindSlotDevices(1)` and added `SettingsS1DeviceChanged`.
   - Synchronized `SettingsS1DeviceBox.SelectedItem` and disabled it while streaming in `UpdateCameraSlotUi(1)`.
   - Removed dead empty viewport event-handler stubs left from earlier header controls removal.
   - Cleaned redundant duplicate text assignments in `ApplySavedSlot`.
   - Updated legacy `ScanCameras_Click` to scan Basler USB.
   - Preserved `CameraIpBox`/`HostIpBox` as `"N/A (USB)"` upon Station 01 USB connect.
   - Updated `Connect(CameraDevice)` to reject non-USB devices on Station 01.
   - Updated `ConnectCameraIp_Click` to reject IP connect for Station 01 Basler.
5. `App/Tests/Program.cs`:
   - Updated regression tests to verify Station 01 default mode `Usb`, strict migration to `Usb`, empty IP/NIC normalization for USB, and USB device auto-selection.
   - Added regression checks for `ResolveKeyForSave` genuine key preservation on Hikrobot slot 2.
   - Added checks for `SettingsS1DeviceBox` presence in XAML and `SettingsS1DeviceChanged` in code-behind.
   - All tests passing: `TOTAL_TEST_FAILURES=0`.
6. `AGENTS.md` & `PROJECT_INDEX.md`:
   - Synchronized architecture notes and mode definitions for Station 01 Basler USB and Station 02 Hikrobot GigE.

## 7. Verification Results
- Offline test runner: `dotnet run --project App/Tests/Tests.csproj` -> `TOTAL_TEST_FAILURES=0`.
- Offline build verification: `dotnet build App/Vision/PlateVision50.csproj -p:OutputPath=bin/DebugOffline/` -> `Build succeeded. 0 Error(s), 12 Warning(s)`.
