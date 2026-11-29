# Read-Only Investigation: Mitsubishi Q06UDEH / QD75D4 Servo Enable Logic (`MAIN` Rung 1..4)
**Date:** 2026-11-06  
**Scope:** Investigation of master servo enable relay `M10` / `M0` and axis enable coils `Y20..Y22` in `PLC/Mitsubishi/DATN_LINE/Robot_GANTRY` following user screenshot review.  
**Safety & Operational Boundary:** Read-only analysis. No physical actuation, no hardware tests, and no PLC/WPF code changes performed. No changes are approved.

---

## 1. Provenance & Artifact Evidence Hashes

1. **User Screenshot Source**:
   - Path: `C:\Users\aml\AppData\Local\Temp\orca-paste-1793958366191-9d07a5b2-a48d-44ff-b0cb-8899de47f970.png`
   - Image Dimensions: 1123 × 850 pixels (PNG format, 28,890 bytes)
   - Visual Content: Live GX Works2 ladder display showing `SM400 -> Y0`, `M10 -> SET/RST M0`, and `M1..M3 / M0 -> Y20..Y22`.
   - Derived Inspection Crops:
     - `Docs/BACKUP_20261106_GX_TRACKING_REWRITE/servo_crop_m10.png` (2x upscale of Rungs 0..4)
     - `Docs/BACKUP_20261106_GX_TRACKING_REWRITE/servo_crop_m10_contacts.png` (3x crop of M10 contact symbol)
     - `Docs/BACKUP_20261106_GX_TRACKING_REWRITE/servo_full_rung_m10.png` (2x full rung width)

2. **Saved Project Compound File (`_hdb`)**:
   - Path: `E:\Orca\DATN\PLC\Mitsubishi\DATN_LINE\Robot_GANTRY\_hdb`
   - File Size: 1,996,288 bytes
   - Timestamp: 2026-11-06 16:01:22
   - SHA-256 Checksum: `C592FC993BB9335F4FA6550AF11042703049D64F468A1177545149EBC160248C`

3. **`MAIN.Program.pou` Bytecode (CFB Stream 18)**:
   - Size: 703 bytes
   - SHA-256 Checksum: `FB0356DDFABFDD9D5C28F9FEC89D8C89DC4D0C9F2257BF085D9411E4AF6BDAEB`
   - Status: Unmodified / Original project bytecode.

---

## 2. Decoded Ladder Logic & Visual Contact Corroboration

### 2.1 Rung 0: PLC Ready Signal
```text
[LD SM400] ---------------------------------------------------- [OUT Y0]
```
- **Bytecode (offset `0x0050`..`0x005d`)**:
  - `0x00`: `LD SM400` (`91 90 01` = Special Relay SM400 Always ON)
  - `0x20`: `OUT Y0` (`9d 00` = Output coil Y0, QD75 PLC READY)
- **Comment**: `PLC READY`

---

### 2.2 Rung 1: Master Servo Enable Latch (`M0`)
```text
      +---[/]--- (M10) ---------------------------------------- [SET M0]
      |
      +---[/]--- (M10) -------[/] (INV) ----------------------- [RST M0]
```
- **Bytecode (offset `0x005e`..`0x0078`)**:
  - `0x0d` on `90 0a`: `LDI M10` (Normally Closed Contact `---[/]---`)
  - `0x23` on `90 00`: `SET M0` (Set Coil M0)
  - `0x14`: `INV` (Invert operation, no device operand)
  - `0x24` on `90 00`: `RST M0` (Reset Coil M0)
- **Visual Contact Symbol Analysis**:
  - Top row contact for `M10`: High-resolution pixel extraction proves two vertical parallel bars traversed by a solid diagonal slash. This is explicitly a **normally closed contact (`---[/]---`)**, NOT an edge pulse contact (no `^`, `v`, `P`, or `F` glyphs).
  - Lower branch: Traversed by a diagonal slash through the horizontal wire, representing the **inverter (`INV`)** operation.
  - Signal Flow: The top branch evaluates `NOT M10`. The lower branch evaluates `NOT (NOT M10) = M10`.

---

### 2.3 Rungs 2, 3, 4: Axis Servo Enable Output Coils (`Y20..Y22`)
```text
[LD M1] --- [OR M0] ------------------------------------------- [OUT Y20]  (Axis 1 Servo ON)
[LD M2] --- [OR M0] ------------------------------------------- [OUT Y21]  (Axis 2 Servo ON)
[LD M3] --- [OR M0] ------------------------------------------- [OUT Y22]  (Axis 3 Servo ON)
```
- **Bytecode (offset `0x0079`..`0x00c9`)**:
  - `0x00` on `90 01` (LD M1) + `0x06` on `90 00` (OR M0) -> `0x20` on `9d 20` (OUT Y20)
  - `0x00` on `90 02` (LD M2) + `0x06` on `90 00` (OR M0) -> `0x20` on `9d 21` (OUT Y21)
  - `0x00` on `90 03` (LD M3) + `0x06` on `90 00` (OR M0) -> `0x20` on `9d 22` (OUT Y22)
- **Comments**:
  - `M0`: `On All Servo`
  - `M1`: `On Ax#1 Servo`, `Y20`: `Servo 1`
  - `M2`: `On Ax#2 Servo`, `Y21`: `Servo 2`
  - `M3`: `On Ax#3 Servo`, `Y22`: `Servo 3`

---

## 3. Boolean Truth Table

*Condition: Q06UDEH CPU in RUN mode, cyclic scan executing, and no conflicting external writers or forced I/O on `M0`.*

| `M10` State | Top Branch Input (`NOT M10`) | Top Coil Action | Lower Branch Input (`INV(NOT M10)`) | Lower Coil Action | Resulting `M0` State | Axis Output Coils `Y20..Y22` | Functional Description |
| :---: | :---: | :---: | :---: | :---: | :---: | :---: | :--- |
| **`0` (OFF)** | **`1` (TRUE)** | **`SET M0` executes** | `0` (FALSE) | `RST M0` idle | **`1` (ON)** | **`Y20=1, Y21=1, Y22=1`** | **Master enable active.** All 3 servo coils energized. `M1..M3` have zero disabling authority. |
| **`1` (ON)** | `0` (FALSE) | `SET M0` idle | **`1` (TRUE)** | **`RST M0` executes** | **`0` (OFF)** | **`Y20=M1, Y21=M2, Y22=M3`** | **Master enable dropped.** Servos de-energize **UNLESS** individual manual overrides `M1..M3` are active. |

---

## 4. Key Engineering Findings & Critical Caveats

### 4.1 Inverted Polarity Corroboration
- **User Observation**: *"M10 nhấn on là of servo oof kiểm tra chắc chắn"*
- **Corroboration**: Logically corroborated by the combination of the `LDI M10` NC contact and the `INV` lower branch.
  - Setting `M10 = 1` resets `M0` to 0, which removes the master enable from `Y20..Y22`.
  - Setting `M10 = 0` sets `M0` to 1, which drives all servo enable coils high.
- **Strict Qualification**: This is a logical corroboration of saved bytecode and screenshot evidence only. **NO physical actuation or site validation occurred.**

### 4.2 Boot & Startup Behavior Qualification
- If internal relay `M10` powers up with value 0 (standard cleared memory default for unlatched M devices), `SET M0` executes on scan 1, asserting all servo enables.
- **Qualification**: Unconditional powerup state cannot be asserted from offline evidence alone. Boot state is conditional on battery-backed latch ranges, project `Device Initial Value` parameters, initialization routines, or external communication masters.

### 4.3 "OFF ALL" Limitation
- Turning `M10 = 1` resets `M0 = 0`, but **does NOT guarantee all servos are disabled**.
- Because `Y20 = M1 OR M0`, `Y21 = M2 OR M0`, and `Y22 = M3 OR M0`, any individual override relay (`M1`, `M2`, or `M3`) held TRUE by another routine or manual force will keep its corresponding servo energized.

### 4.4 Drive Command vs Real Drive Feedback
- Coils `Y20`, `Y21`, and `Y22` are strictly **command outputs** from the PLC to the drive amplifiers.
- They provide **zero feedback** regarding whether the drives have main 3-phase AC power, whether dynamic brakes are released, or whether a drive fault is present.
- Real drive ready status must be obtained from verified drive alarm/ready lines or QD75 module status registers. (Note: `Md.20` represents axis operating status/feed position, not drive-ready status; exact `Md.31` status bits are unverified in this project).

### 4.5 Motion & Safety Interlock Absence
- The `M10 / M0` rungs contain **no motion interlocks**.
- Setting `M10 = 1` during active interpolation (e.g. Tracking FSM State 20 or 30) abruptly drops the master enable coil without a controlled deceleration or controlled stop profile.

---

## 5. Transport & Commissioning Audit

- **WPF (`App/`)**: Repo-wide search confirms **zero references to `M10`**. No UI button, ViewModel property, or MC Protocol tag is bound to `M10`.
- **TwinCAT (`PLC/TwinCAT/`)**: Zero references to `M10`. No ADS route or mapped symbol exists.
- **MAIN Ladder (`PLC/Mitsubishi/DATN_LINE/Robot_GANTRY`)**: Explicitly contains `M10`, but lacks any commissioned communication interface to external software.

---

## 6. Conclusion & Status

1. **WPF Direct Write Blocked**: Directly adding a WPF button to toggle `M10` over MC Protocol or ADS is **BLOCKED and REJECTED**:
   - Inverted polarity: A UI "Servo ON" command sending 1 would turn servos OFF.
   - Boot hazard: Default 0 values force servos ON.
   - Missing feedback: UI would reflect an inverted command coil rather than physical amplifier status.
   - Uncontrolled drop: Dropping servo enables mid-motion causes uncontrolled deceleration or mechanical drop.
2. **Required Resolution Path (Requires Formal Engineering Change)**:
   - Redesign `MAIN` servo enable logic to follow a fail-closed, active-high architecture (`LD M_Enable -> OUT M0`).
   - Integrate safety relay / E-Stop contacts in series with servo enable outputs.
   - Establish verified status feedback registers before exposing controls in WPF.
3. **Current Project Status**: Read-only investigation complete. No code changes, no GUI edits, and no physical actions performed.
