# CC-Link / Fieldbus Hardware Inventory — Windows IPC

- Host: `AML` (Windows 10 Enterprise LTSC 10.0.19044, x64)
- Board: ASUS/AMI desktop, BIOS 4.6.5 (2013-12-10), Intel Core i7-3770
- Inventory date: 2026-11-12
- Mode: READ-ONLY (no driver install/rollback, no device enable/disable, no bus scan, no transmit, no config write)

## A. Installed CC-Link / fieldbus card

| Field | Value (exact, from OS) |
|---|---|
| Friendly name | `PCI MELSEC CC-LINK Ver.2 Controller` |
| Manufacturer | `MITSUBISHI ELECTRIC CORPORATION` |
| Device instance ID | `PCI\VEN_10BA&DEV_0616&SUBSYS_060110BA&REV_00\4&3E98375&0&78F0` |
| Hardware IDs | `PCI\VEN_10BA&DEV_0616&SUBSYS_060110BA&REV_00`; `PCI\VEN_10BA&DEV_0616&SUBSYS_060110BA`; `PCI\VEN_10BA&DEV_0616&CC_028000`; `PCI\VEN_10BA&DEV_0616&CC_0280` |
| PNP class | `Mccbd2` (class GUID `{88fb5676-5c9c-11d4-badf-b000b0aaf036}`) |
| Status / problem | `OK` / `CM_PROB_NONE` (ConfigManagerErrorCode 0) |
| Service | `Mccbd2` (running) |
| PCI location | `PCI bus 4, device 15, function 0` |
| Location paths | `PCIROOT(0)#PCI(1E00)#PCI(0F00)`; `ACPI(_SB_)#ACPI(PCI0)#ACPI(P0P1)#PCI(0F00)` |
| Bus number / address | 4 / 983040 (0xF0000) |
| Driver INF | `oem76.inf` (DriverStore `mccbd2.inf_amd64_7b285e1534899d2a`) |
| Driver provider / version / date | MITSUBISHI ELECTRIC CORPORATION / `1.10.0.20` / `2016-07-06` |
| Driver file | `C:\Windows\System32\drivers\Mccbd22k.sys` |
| Driver file size / mtime | 65,024 bytes / 2024-07-24 07:16:42 |
| Driver file version resource | EMPTY (no FileVersion/CompanyName in the .sys) |
| Driver signature | `IsSigned=False` (Win32_PnPSignedDriver); catalog `Mccbd22k.cat` present in DriverStore |
| Install date | 2026-07-02 14:25:52 |

Notes: The device is present and started with no error code. The `.sys` file carries no version resource; the only driver version string is the INF/registry value `1.10.0.20`.

## B. Network adapters

| Name | Description | MAC | Link speed | Status | Physical | IPv4 / gateway |
|---|---|---|---|---|---|---|
| Ethernet | Intel(R) 82579LM Gigabit Network Connection | C4-00-AD-2B-34-24 | 1 Gbps | Up | Yes | 192.168.3.10 / none |
| Ethernet 2 | TwinCAT-Intel PCI Ethernet Adapter (Gigabit) | C4-00-AD-2B-34-25 | 100 Mbps | Up | Yes | 192.168.10.153 / 192.168.10.1 |
| Ethernet 3 | Intel(R) I350 Gigabit Network Connection | 78-D0-04-2B-02-3A | 0 bps | Disconnected | Yes | none / 192.168.10.1 |
| Ethernet 4 | Intel(R) I350 Gigabit Network Connection #2 | 78-D0-04-2B-02-3B | 1 Gbps | Up | Yes | 192.168.100.113 / none |
| Tailscale | Tailscale Tunnel (Wintun) | (none) | 100 Gbps (reported) | Up | Virtual | 100.97.189.73; IPv6 fd7a:115c:a1e0::a62b:bd4a |
| Local Area Connection* 1-8 | WAN Miniport (SSTP/IP/IPv6/L2TP/IKEv2/PPTP/PPPOE/Network Monitor) | (none) | 0 bps | Up/Disconnected | Virtual | none |
| Teredo / IP-HTTPS / 6to4 / Kernel Debug | pseudo/tunnel/miniport | (none) | 0 bps | Not Present | Virtual | none |

Physical NIC drivers: 82579LM `12.17.10.8`; I350 `14.0.7.0`; TwinCAT adapter (Intel 82574L, `PCI\VEN_8086&DEV_10D3...`) driver `3.1.0.3608` provider Beckhoff (`oem55.inf`).

## C. Devices with driver problems

| Device | Device ID | Status | Problem code | Service |
|---|---|---|---|---|
| Microsoft PS/2 Mouse | `ACPI\PNP0F03\4&EDD42F&0` | Error | 24 (`CM_PROB_DEVICE_NOT_THERE`) | i8042prt |
| Standard PS/2 Keyboard | `ACPI\PNP0303\4&EDD42F&0` | Error | 24 (`CM_PROB_DEVICE_NOT_THERE`) | i8042prt |

No Code 28 / Code 10 devices. The CC-Link board has no problem. No unnamed/unknown PCI devices were found.

## D. TwinCAT / MELSOFT presence

- TwinCAT 3.1 (Build 4024): installed, `3.1.4024.78`; x64 Driver Package `3.1.4024.76`; XAE Shell `1.23.0.0`; path `C:\TwinCAT\3.1\` (drivers under `C:\TwinCAT\3.1\Driver`).
- TwinCAT services running: TcSysSrv, TcRouter/TcRTime/TcPlc30/TcNc/TcIo*, TcAdsGitServer, TF3300 Scope Server, etc.
- GX Works2: installed, versions recorded include `1.630.00001`, `1.620.00001`, `1.605.00001`; path `C:\Program Files (x86)\MELSOFT\` (plus `C:\GX works 3\`).
- GX Works3: installed, `1.120.04296` / `1.120A` / `1.96.03541` / `1.80.03045`; path `C:\Program Files (x86)\MELSOFT\`.
- MELSOFT EZSocket: installed under `C:\Program Files (x86)\MELSOFT\Easysocket\` and `C:\Program Files (x86)\EZSocket\`.
- MX Component: installed (uninstall entry), path `C:\MELSEC`.
- CC-Link board software: `SW1DNC-CCBD2-B` v`1.26C`, publisher MITSUBISHI ELECTRIC CORPORATION, path `C:\MELSEC`, installed 2026-07-02.
- CC-Link board utility: `C:\MELSEC\CCBD2\Utl\CCBD2UTL.exe` (372,736 bytes, 2015-08-21; no version resource).
- OMRON CX-One V4 4.60.0005 present. Hilscher SYCONnet / EnDevCfg software present (`C:\Program Files (x86)\Hilscher GmbH`), but NO Hilscher PnP hardware device was found.

## E. CC-Link board configuration (registry / project)

Registry keys tried (read-only):

- `HKLM\SYSTEM\CurrentControlSet\Services\Mccbd2` — FOUND
- `HKLM\SYSTEM\CurrentControlSet\Services\Mccbd2\Parameters` — FOUND
- `HKLM\SYSTEM\CurrentControlSet\Services\Mccbd2\Parameters\Device` — NOT FOUND
- `HKLM\SYSTEM\CurrentControlSet\Services\Mccbd22k` — NOT FOUND
- `HKLM\SYSTEM\CurrentControlSet\Services\EventLog\System\Mccbd2` — FOUND
- `HKLM\SOFTWARE\MITSUBISHI` — FOUND
- `HKLM\SOFTWARE\WOW6432Node\MITSUBISHI` — FOUND
- `HKLM\SOFTWARE\WOW6432Node\MITSUBISHI\SWnDNC-CCBD2-B` — FOUND
- `HKLM\SOFTWARE\WOW6432Node\MELSOFT` — NOT FOUND
- `HKCU\SOFTWARE\MITSUBISHI` — FOUND
- `HKCU\SOFTWARE\WOW6432Node\MITSUBISHI` — NOT FOUND

Exact values found:

`HKLM\SYSTEM\CurrentControlSet\Services\Mccbd2`
- `Start` = 3 (demand), `Type` = 1 (kernel driver), `ErrorControl` = 1, `Group` = `Extended base`
- `Version` = `26C`, `TimeOut` = 30, `RetryCount` = 3, `StopBdReset` = 0, `FileDate` = `150821`
- `ImagePath` = `\SystemRoot\System32\drivers\Mccbd22k.sys`, `Owners` = `oem76.inf`
- Subkeys: `Communication`, `Mcclnk0`..`Mcclnk3`, `Parameters`, `SwInfomation`, `Enum`

`HKLM\SYSTEM\CurrentControlSet\Services\Mccbd2\Parameters\Channel_00081` .. `Channel_00084` (4 channels)
- `ManualFlg` = 0, `IRQ` = 0, `TPortMemoryBase` = 0, `IOBase` = 0 (all four channels)

`HKLM\SYSTEM\CurrentControlSet\Services\Mccbd2\SwInfomation\Channel_00081`
- `Station` = 1 (0x1), `BaudRate` = 4 (0x4), `Mode` = 512 (0x200), `ActionSetting` = 1 (0x1)
- `SubMstInfo` = 0, `WdtInterval` = 0, `LinkRefreshCycle` = 1, `DataLinkMode` = 0

`...\SwInfomation\Channel_00082` .. `Channel_00084`
- `Station` = 1, `BaudRate` = 4, `Mode` = 0, `ActionSetting` = 0
- `SubMstInfo` = 0, `WdtInterval` = 0, `LinkRefreshCycle` = 1, `DataLinkMode` = 0

`HKLM\SYSTEM\CurrentControlSet\Services\Mccbd2\Communication\CCBD2\Parameters`
- `Port_00001` .. `Port_00004` = identical REG_BINARY blob:
  `434342443200000010004402000126200700140016004400480043435053000000000000000043435045`
  (ASCII: `CCBD2` ... `CCPS` ... `CCPE`)

`HKLM\SOFTWARE\WOW6432Node\MITSUBISHI\SWnDNC-CCBD2-B`
- `CurrentVersion\Description` = `CC-Link Ver.2 Driver`
- `CurrentVersion\MajorVersion` = 1, `MinorVersion` = `26C`, `InstallPath` = `C:\MELSEC`, `InstallVersion` = 1
- `CCBD2UTL\File Version` = `2015-08-21`, `File Location` = `C:\MELSEC\CCBD2\UTL\CCBD2UTL.exe`

`HKLM\SOFTWARE\MITSUBISHI\SWnDN-REPROA\CurrentVersion`
- `Name` = `SW1DNC-CCBD2-B`, `InstallPath` = `C:\MELSEC\EasysocketBD\`, `Organization` = MITSUBISHI ELECTRIC CORPORATION

Interpretation status: The registry stores raw DWORDs only. **Master vs local station, occupied stations, transmission speed/baud label, Ver.1 vs Ver.2 label, and link-scan setting are NOT stored as readable text in these keys.** The authoritative project is the binary `.cbd` file. No semantic decoding is asserted here (would be inference).

Board config project file found:
- `C:\Users\aml\Desktop\Test_CC-Link.cbd` — 704 bytes, 2026-07-02 17:24:51; header `CCBD2`, contains `SWnDNC-CCBD2-B`.
- Related GX Works projects (not CCBD2 board projects): `C:\Users\aml\Desktop\Test_CC-link.gxw`, `C:\Users\aml\Desktop\Test_PLC_Q\CClink.gxw`.
- Driver package folder: `C:\Users\aml\Desktop\sw1dnc-ccbd2_b_26c\sw1dnc-ccbd2-b_26c\` (x64/x86 INF+CAT).

## F. All VEN_10BA devices / other Mitsubishi fieldbus boards

- `PCI\VEN_10BA*` present + non-present instances: exactly **1** — the CC-Link Ver.2 controller above.
- No MELSECNET, PROFIBUS, or other Mitsubishi fieldbus PnP device found.
- Other non-Mitsubishi PCI board present: `AjinExtek AXT_PCIB_BPHD(64-Bit)`, `PCI\VEN_10B5&DEV_9050&SUBSYS_00835977&REV_02`, status OK, service `AXTPCIB_64` (not a Mitsubishi board; listed for completeness).

## G. Evidence files

All under `E:\Orca\DATN\Docs\CCLINK_HARDWARE_INVENTORY_20261112\`:

- `01_pnp_all.txt` — full PnP device list
- `02_vendor_filtered.txt` — vendor/keyword filtered devices
- `03_problem_devices.txt` — non-zero ConfigManagerErrorCode devices
- `04_pci_devices.txt` — all PCI devices
- `05_system_slots.txt` — Win32_SystemSlot
- `06_net_pnp.txt` — Net-class PnP devices
- `07_net_adapters.txt` — Get-NetAdapter (incl. hidden)
- `08_ipconfig.txt` — Get-NetIPConfiguration
- `09_ipaddresses.txt` — Get-NetIPAddress
- `10_win32_netadapter.txt` — Win32_NetworkAdapter
- `11_win32_netconfig.txt` — Win32_NetworkAdapterConfiguration
- `12_services_vendor.txt` — vendor services
- `13_drivers_vendor.txt` — vendor kernel drivers
- `14_signed_driver_vendor.txt` — Win32_PnPSignedDriver vendor filter
- `15_bios.txt`, `16_baseboard.txt`, `17_os.txt`
- `18_device_location_driver.txt` — location paths + driver props
- `19_installed_software.txt` — uninstall registry entries
- `20_vendor_registry_keys.txt` — vendor registry key enumeration
- `21_tool_paths.txt` — TwinCAT/MELSOFT path checks
- `22_vendor_folders.txt` — vendor folder discovery
- `23_cclink_files.txt` — CC-Link named files under Program Files/TwinCAT
- `24_driver_files.txt` — driver file versions
- `25_unnamed_or_error.txt` — unnamed/error-state devices
- `26_cclink_board_deep.txt` — board deep dive (location, driver, files, registry, VEN_10BA)
- `27_cclink_registry_config.txt` — full recursive registry dump + utility/config search
- `28_board_config_projects.txt` — C:\MELSEC tree, `.cbd` hex, CCBD2UTL info
- `29_manual_decode.txt` — manual excerpts with page cites and `.cbd` structural analysis

## H. Uncertainties

- [INFERENCE] none used for board identity/model/slot/driver: all values above are read from OS/WMI/PnP/registry/file metadata.
- Registry `BaudRate=4`, `Mode=0x200` etc. are raw DWORDs; their human-readable meaning (e.g. 10 Mbps vs 156 kbps, master vs local, Ver.1 vs Ver.2) is not documented in the registry and was not decoded.
- The `.cbd` project is binary; its stored station/baud/mode fields were not decoded.
- `Win32_SystemSlot` returned only generic `J6B2/J6B1/J6D1/J7B1/J8B4` entries with empty SlotType; physical slot label for the CC-Link card is not exposed. PCI bus/device/function is authoritative.
- Driver `IsSigned=False` is reported by Win32_PnPSignedDriver; the DriverStore catalog file exists. Signature validity was not re-verified.

## Manual decode

Source: `C:\MELSEC\CCBD2\Manual\sh080527engaf.pdf` (6,778,341 bytes, 352 pages), read-only text extraction. Raw excerpts: `29_manual_decode.txt`.

Observed registry set: `SwInfomation\Channel_00081` = Station `0x1`, BaudRate `0x4`, Mode `0x200`, ActionSetting `0x1`, SubMstInfo `0x0`, WdtInterval `0x0`, LinkRefreshCycle `0x1`, DataLinkMode `0x0`.

| Field | Manual finding | Cite |
|---|---|---|
| Station = 1 | Sta. No. `0` = Master station; Sta. No. `1` to `64` = Local station (Default) or Standby master station. SB0061 Host type: OFF = Master (station number 0), ON = Local (station numbers 1-64). Observed `1` is a non-master station number, i.e. **Local station number 1** (not master). | Section 6.1, Table 6.1 item 1), p.6-2 (PDF p.130); Appendix 2.1 SB0061, p.App-19 (PDF p.285) |
| ActionSetting = 1 | **NOT DOCUMENTED.** No parameter or SB/SW named "ActionSetting" exists in Table 6.1 or Appendix 2. Cannot be decoded. | Table 6.1 p.6-2; Appendix 2 pp.App-17-App-28 |
| Mode = 0x200 | **NOT DOCUMENTED numerically.** The manual defines Mode only as a selection: Remote net ver.1 mode (Default), Remote net ver.2 mode, Remote net additional mode, Offline. `0x200` is not a documented mode/bit code; cannot confirm "Ver.2 mode" or "master flag" from the manual. | Table 6.1 item 3), p.6-2 (PDF p.130); Section 5.6 p.5-15 |
| BaudRate = 4 | **NOT DOCUMENTED numerically.** The manual lists selectable rates only: 156 kbps, 625 kbps, 2.5 Mbps, 5 Mbps, 10 Mbps (Default). No integer code to bit/s mapping is published; `4` cannot be mapped to a rate from this manual. | Table 6.1 item 2), p.6-2 (PDF p.130) |
| SubMstInfo = 0 | Value matches the documented default for "Standby master station No." (range 0-64, Default 0); the registry field name itself is not documented. Value correspondence only, not a decoded semantic. | Table 6.1 item 9), p.6-2 |
| WdtInterval = 0 | Documented item: Driver WDT Monitoring Time, unit 8 ms, range 1-32767, Default "No setting". `0` is outside the stated range and consistent with "No setting"; registry encoding not documented. | Table 6.1 item 11), p.6-2 |
| LinkRefreshCycle = 1 | Documented item: Link refresh cycle, unit ms, range 1-1000, Default "No setting". `1` is within range; registry encoding not documented. | Table 6.1 item 13), p.6-2 |
| DataLinkMode = 0 | **NOT DOCUMENTED** as a parameter name. Cannot be decoded. | Table 6.1 p.6-2 |

Result for the current set: **Station=1 maps to Local station, station number 1, not master** (documented Sta. No. semantics). This assumes `SwInfomation` reflects the applied parameter set; the registry schema itself is undocumented and the live board was not queried. `Mode=0x200` and `BaudRate=4` remain undecoded: the manual publishes no registry/bitfield or integer-code mapping.

`.cbd` file: **UNDECODED**. `Test_CC-Link.cbd` = 704 bytes; header `40 00 00 00 80 02 00 00 02 00`, ASCII `CCBD2` at 0x00A, 8-byte timestamp-like field at 0x010 (`1A 07 02 11 18 33 02 00`, matches mtime 2026-07-02 17:24:51 - [INFERENCE]), product string `SWnDNC-CCBD2-B` at 0x01C, then four identical 42-byte records at 0x0FC/0x18A/0x210/0x296: `"CCBD2"+00 00 00+10 00 44 02 00 01+12x00+"CCPS"+8x00+"CCPE"`. The same 42-byte skeleton is stored in registry `Communication\CCBD2\Parameters\Port_00001..00004` (with `26 20 07 00 14 00 16 00 44 00 48 00` where `.cbd` has zeros). The manual's Appendix 7 "Parameter backup/restore tool" (p.App-56-App-61) documents the tool and file-name rules only, not the file format or extension.

Q80BD-J61BT11N capability (confirmed): Master and Local interface board (Introduction p.A-14); Ver.1 and Ver.2 modes (Table 6.1 item 3, p.6-2; Appendix 11 p.App-70). Maximum 64 connected stations (Table 3.1 p.3-2; 3.2.1 p.3-4); occupied 1-4 stations (Table 3.1 p.3-2; Table 6.1 item 5 p.6-2); max 4 boards per system (Table 3.1 p.3-2); Ver.2 per-system limits 8192 RX/RY, 2048 RWw, 2048 RWr (Table 3.2 p.3-3).
