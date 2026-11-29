# CC-Link Master-in-PC Feasibility — 2026-11-12

Read-only assessment. Card presence is now CONFIRMED by OS PnP inventory (2026-11-12); no PLC/ADS/CC-Link access, no build, no edits outside this file. "[INFERENCE]" = vendor/architecture reasoning, not repo- or disk-verified.

## 0. Confirmed card on this IPC (OS PnP + DriverStore, read-only)

**Identity.** Device "PCI MELSEC CC-LINK Ver.2 Controller", MITSUBISHI ELECTRIC CORPORATION; `PCI\VEN_10BA&DEV_0616&SUBSYS_060110BA&REV_00`; PnP class/service `Mccbd2`; status OK. Driver on disk: `C:\Windows\System32\DriverStore\FileRepository\mccbd2.inf_amd64_7b285e1534899d2a\mccbd2.inf` — `Class=Mccbd2` ("MELSEC CC-Link Device"), `DriverVer=07/06/2016,1.10.000.20`, device desc "PCI MELSEC CC-LINK Ver.2 Controller", kernel service `Mccbd2` → `Mccbd22k.sys` (`mccbd2.inf:4,10-13,23,40-48,65-67`). [INFERENCE] PCI (not PCIe) + "Ver.2 Controller" is consistent with the Q80BD-J61BT11N family; the **exact order code is NOT proven**. No board utility, API header/library or manual was found under `C:\Program Files (x86)\MELSOFT` (only `CCLinkBoard.bmp` icons), so Q80BD-J61BT11N remains an inference.

**Master/local capability.** **UNVERIFIED for this unit.** No board manual/help/API is installed on disk to cite. Mitsubishi documents this board family as CC-Link Ver.2 master/local capable; that is [INFERENCE], not proven here. Therefore "PC master + QJ61BT11N local station" is plausible for the family but unverified for this card/driver.

**Ver.2 master with a Ver.1 remote device.** The card is a Ver.2 controller; mixed Ver.1/Ver.2 is normally a per-station master setting [INFERENCE, not verified]. FR-A8NC is a Ver.1 remote device (32 RX/RY bits, 4 RWw/RWr — `design:155-156`). The rack list says **QJ61BT11 (non-N)** at slot 5 (`TASK…:13`), while the design assumes QJ61BT11N; the non-N is Ver.1-only. Resolve exact module before any network plan. All nodes need the same baud (`Pr.543`), Ver. mode/station type, occupied stations and termination. A 15-word gantry block cannot fit one Ver.1 station's 4 RWw/RWr; Ver.2 may allow more per station (exact size unverified), otherwise multiple stations are required.

**Inverter premise.** The only inverter in evidence is **Inovance MD200** on ST-2318 DO0 + ST-4424 AO1 (`MAIN:44-46`; `FB_InovanceMD200Conveyor:11-13`). No FR-A8NC is in evidence and no inverter station is confirmed on CC-Link (`GX…:19-21,32-39`). "The inverter is a CC-Link slave" is unproven and probably false for the live machine.

**Driver/API ownership.** `Mccbd2` is a Windows **kernel** PnP driver (`ServiceType=1`, `StartType=3`; `mccbd2.inf:43-48`). The board is owned by Windows, not by TwinCAT real-time; a TwinCAT real-time task cannot own it [INFERENCE: no TC3/RTOS driver found]. The command source must be a Windows user-mode process: a **dedicated Windows service/daemon** (preferred) or the WPF app. It can be part of the existing solution only as a **separate process**; embedding it in WPF ties the conveyor command source to operator-UI lifetime and bypasses the ADS single-writer gateway (`LineMailboxProtocol.cs:566-571`). Must be built: vendor-API loading, master config (station 0, Ver.2, baud, station list), link-image map (inverter RY/RWw; Q local-station RWw/RWr; gantry words/bits only if ever), and a watchdog that zeroes run outputs on app exit. Link scan continues regardless; a WPF/Windows crash leaves the **last written RY image** on the wire [INFERENCE] — no board-level application watchdog is proven.

**Go/no-go.** **NO-GO** for production "card = master / PLC-Q local station / inverter slave". **GO (bench only)** on an isolated segment with no machine motion and no safety claim, to prove the driver/API and master mode. Minimal safe alternative: keep the **QJ61BT11N as master** and leave the card unused; the MC gantry link stays untouched. Evidence that would change the verdict: (i) vendor doc/API proving master mode on this exact card; (ii) verified QJ61BT11N local-station mode and refresh ranges; (iii) a real FR-A8NC (or CC-Link gateway) inverter on the segment; (iv) a deterministic command process with a tested PC-crash watchdog/fail-safe; (v) safety review proving the independent E-stop never depends on the PC.

## 1. Current topology (who is master of what)

- **Line supervisor: TwinCAT 3 PLC (IPC, ADS 851).** WPF/HMI talks only ADS symbols (`App/Vision/Vision/LineMailboxProtocol.cs:6-15,227`; `App/Vision/Dashboard.cs:96-99`).
- **TwinCAT → PLC-Q: Mitsubishi MC Protocol binary 3E over TCP `192.168.3.39:5010`.** TwinCAT is MC client; Q06UDEH is MC server. Evidence: `PLC/TwinCAT/DATN/PLC1/POUs/MAIN.TcPOU:9-18,393-403`; `FB_MelsecTcpConfig.TcPOU:7-8`; `DUTs/E_MelsecDevice.TcDUT:5`.
- **PLC-Q owns motion:** QD75D4 slot 1 / start XY `0000` (`Docs/TASK_MRJ4A_QJ71C24N_ABS_SCARA_20261110.md:9-13`), gantry contract D100..D114 + M1000 START/M1001 ACK/M105 cancel (`DUTs/ST_QD75_Command.TcDUT:6-14`, `ST_QD75_Feedback.TcDUT:6-9`, `FB_QD75CommandPublisher.TcPOU:252-255`, `Docs/TAG_MATRIX.md:74`).
- **Conveyor today is NOT CC-Link in evidence:** TwinCAT EtherCAT Crevis ST-2318 DO0 + ST-4424 AO1 → Inovance MD200 VFD; speed/distance from ST-5114 (`MAIN.TcPOU:31-69`; `FB_InovanceMD200Conveyor.TcPOU:11-13,29-31`; `TAG_MATRIX.md:12,18-19`).
- **Planned CC-Link segment:** QJ61BT11(N) slot 5, start XY `0100`H → BFM `U10\G` (`TASK…:13`; `Docs/CCLINK_INVERTER_CONVEYOR_20261112.md:5,22`; `PLC/Mitsubishi/Conveyor.st:3`). In that design **the PLC module is master**, station 1 is an FR-A8NC inverter; uncommissioned, POU unregistered (`design:11-18,163-165,178-188`). GX could not read the station list or confirm an inverter station (`Docs/GX_CCLINK_READONLY_INSPECTION_20261112.md:19-21,32-39`).
- **Link data split:** ADS = all HMI telemetry/commands; MC = D100..D114/M1000/M1001/M105/M102..M104 and servo M0..M3/M10/Y20..22 echoes (`TAG_MATRIX.md:49-68`); CC-Link (planned) = inverter RX/RY + RWw/RWr only (`design:24-46`).

## 2. Variant matrix — "PC card = CC-Link master"

### a) This card: Mitsubishi CC-Link Ver.2 PCI (likely Q80BD-J61BT11N) + QJ61BT11N local station + FR-A8NC remote device
Required [INFERENCE unless cited]: Mitsubishi Windows CC-Link board driver + API/utility; board set as **master (station 0)**, Ver.1/Ver.2 consistent with all stations, baud matching every node; station list declaring local station occupancy (1–4) and inverter (1 station, `Pr.544=0`); QJ61BT11N switched **master → local station** (station 1..64, occupied-station count, same baud, refresh RX/RY/RWw/RWr to unused devices); inverter `Pr.542/543/544`, `Pr.79/340`, fail-safe `Pr.500..502/779` (`design:104-116`); terminating resistors both ends, standard CC-Link cable.
Works: a QJ61BT11N local station keeps running beside the Q CPU ladder; link scan is performed on the board, so Windows jitter does not corrupt the wire protocol; inverter becomes a normal remote device station (32 RX/RY bits, 4 RWw/RWr words — `design:155-156`).
Breaks: one master per network — QJ61BT11N **cannot stay master**; `Conveyor.st` writes master-mode BFMs `U10\G352/G480/G481` (`Conveyor.st:126-132`) and becomes invalid [INFERENCE on local-station BFM direction]; the live MD200 DO/AO conveyor path must be abandoned/replaced; command generation moves to a **Windows user-mode app** (a TwinCAT real-time task cannot own a PCI Windows driver) [INFERENCE]; PC crash/app stop leaves the last RY image on the wire; safety gating must be re-homed; all ADS telemetry built on MC must be redefined.
Effort/risk: **high / high** (new PC service + driver, PLC ladder bridge, full network re-commission, safety review).

### b) Hilscher CIFX CC-Link
cifX CC-Link interfaces are slave-oriented; a slave board cannot be master — **blocked** for this question [INFERENCE; confirm exact order code]. If a master-capable Hilscher product is intended, it inherits every issue in (a) plus a different toolkit (SYCON.net/cifX API). Effort/risk: **high / high**, unverified.

### c) Generic/unknown card (no model, no vendor API)
**Blocked.** Without model, driver/API, master capability, station/baud/Ver settings and diagnostics, no claim of operation is possible. Do not insert/configure/power it on the machine bus for this assessment.

## 3. Specific answers

**3.1 Can PLC-Q be a CC-Link slave/local station while running its own ladder?**
Yes in principle: a local station is an intelligent module; the Q06UDEH CPU continues its ladder and MC server [INFERENCE]. Required: QJ61BT11N set to **local station** (not master), unique station number, occupied-station count, same baud/Ver.1 mode, refresh parameters to unused device ranges; the **master (PC) holds the station list**. The local station does not itself own the inverter. This is a module-mode/parameter change, not a ladder-only change.

**3.2 Can the IPC master replace the MC TCP link for D100..D114 / M1000/M1001/M105?**
Not as a drop-in, and it should not. CC-Link cyclic data is a fixed link image, not device read/write; PLC-Q would need new ladder mapping of link words/bits onto D100..D114/M1000/M1001/M105. TwinCAT side would need `FB_MelsecTcpConfig`, `FB_MelsecRead/Write`, `FB_QD75CommandPublisher` and `MAIN` connection/telemetry replaced, and WPF assumptions (`bPlcQConnected`, `bPlcQError`, `nGlueCommErrorID`, `bStopCommandConfirmed`) redefined (`MAIN:9-18,401-403`; `Dashboard.cs:96-99`). Keep MC: it is independent and already commissioned-by-design.

**3.3 Inverter and Conveyor.st**
FR-A8NC is required **only if** the inverter is a Mitsubishi FR-A series. Evidence points to an **Inovance MD200** driven by ST-2318 DO + ST-4424 AO (`MAIN:44-46`; `FB_InovanceMD200Conveyor:11-13`), for which FR-A8NC does not apply. With FR-A8NC it is a remote device station (bit + word I/O) and `Conveyor.st`'s `U10\G224/225/352/480/481/668/680/690` mapping is master-module BFM only; under a PC master the data lives in the board API, and under a local station the master owns RY/RWw — so `Conveyor.st` cannot be reused unchanged either way.

**3.4 Safety**
CC-Link is **not** a safety bus; FR-A8NC has no STO/safety function. The hardwired E-stop chain must independently remove power/run from inverter and QD75 servo (`MAIN:405-412`; `TAG_MATRIX.md:75`). Fail-safe on comm loss is inverter-side `Pr.500..502/779`, and `Pr.502=3/4` explicitly needs an external emergency stop (`design:113`). New failure mode with a PC master: board keeps scanning with a stale output image after a WPF/app/Windows crash — the PC becomes a single point of failure for conveyor stop. Any design must define and test master-failure behaviour and an independent PLC/hardware run-permit removal.

**3.5 ADS telemetry**
If MC is kept: `bServo*` snapshots/echoes (MC reads of M0..M3/M10/Y20..22), `bPlcQConnected/Error`, and gantry FIFO remain valid (`TAG_MATRIX.md:9,49-68`; `FB_ServoMasterEnable.TcPOU:18,125`). FIFO is TwinCAT-internal (`FB_CameraProductQueue.TcPOU:95`) and `rConveyorSpeed` comes from the EtherCAT ST-5114 (`MAIN:31-40`), so both survive any CC-Link change. Conveyor command telemetry (`rMD200_*`, `bRUN_DO`, `nAO1_Raw`) survives only if the MD200 DO/AO path survives; it is unrelated to CC-Link. If MC is replaced, every `bPlcQ*`/`bServo*` semantic must be rebuilt.

## 4. Minimal-change recommendation

Keep **QJ61BT11N as CC-Link master** (the existing `Conveyor.st` design) and keep **MC TCP** for gantry. If a PC card must be master, the least-bad shape is a **separate PC-owned CC-Link segment carrying only the inverter**, PLC-Q retaining an independent hardwired run-permit and the untouched MC gantry link — but that inserts a Windows hop and duplicates authority, and it is still worse than PLC-side master.

**Verdict:** PLC-side master is strictly better here. The card is confirmed present but its master/local capability and API are unverified; a PC master is architecturally possible only after reconfiguring the QJ61BT11N to local station, rebuilding the inverter mapping, and accepting a non-real-time Windows single point of failure in the conveyor stop path. Nothing in the repo shows a benefit that offsets that, and the live conveyor is not even proven to be a CC-Link inverter.

## 5. Blocking unknowns (physical verification required)

1. Exact order code and vendor API/utility for `PCI\VEN_10BA&DEV_0616`; master/local capability on this unit is still unproven (no manual/API found on disk).
2. Actual Q-rack module: QJ61BT11 vs QJ61BT11N, slot 5, start XY `0100`H, current mode; station list unreadable in GX (`GX…:19-21,32-39`).
3. Actual inverter: Inovance MD200 (DO/AO) vs Mitsubishi FR-A + FR-A8NC; `Conveyor.st` assumes the latter (`design:5,14`).
4. Whether any inverter/remote station exists on CC-Link today (unknown #3 in `GX…`).
5. Ver.1/Ver.2 compatibility of board + FR-A8NC, occupied stations, total ≤64, baud and `Pr.543`, termination.
6. Q-side refresh device ranges and ownership of RY/RWw under a PC master.
7. `Pr.500..502/779` values and the mandatory external E-stop; master-crash test plan.
8. Whether TwinCAT can reach the board at all (expected: no real-time path) — confirm vendor API is Windows user-mode only.
9. Whether the PLC-Q MC server can remain enabled while a CC-Link local station is added (independent Ethernet parameter check).

## Verdict

1. "PC card master + PLC and inverter slaves" is possible on paper only for the QJ61BT11N-as-local-station part; the inverter part is unproven and likely a different device than assumed.
2. It is not a drop-in: single-master rule, invalid `Conveyor.st`, and a Windows non-real-time master make it a redesign, not a card swap.
3. It must not replace the MC TCP gantry link; that link is independent, deterministic, and already contract-complete.
4. It adds a PC-crash single point of failure in the conveyor stop path with no demonstrated benefit.
5. **Do not adopt. Keep the PLC-side CC-Link master (existing design) and the MC gantry link; revisit only if on-site evidence shows the QJ61BT11N cannot be master.**
