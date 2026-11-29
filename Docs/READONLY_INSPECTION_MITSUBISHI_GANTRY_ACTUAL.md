# Read-Only Inspection Report: Mitsubishi Q06UDEH / QD75D4 Actual Project Artifacts

**Inspection Date**: 2026-11-06  
**Target Project**: `PLC/Mitsubishi/DATN_LINE/Robot_GANTRY`  
**Host Controller**: Mitsubishi MELSEC-Q Q06UDEH (IP: 192.168.3.39)  
**Positioning Module**: QD75D4 (Slot 0, Start I/O: 0x0000..0x001F)  
**Safety & Operational Constraints**: Strictly Read-Only offline inspection. Zero online connections, zero PLC controller writes/downloads, zero forcing, zero hardware motion.

---

## 1. Provenance & Artifact Hashes

All evidence files, raw extracted texts, hexdumps, screenshot, and decoders have been archived under `Docs/READONLY_MITSUBISHI_EVIDENCE_20261106/`:

### 1.1 Disk Artifacts (`PLC/Mitsubishi/DATN_LINE/Robot_GANTRY`)

| File Name | Size (Bytes) | SHA-256 Checksum | Classification |
|---|---:|---|---|
| `projectlist.xml` | 1,026 | `6a2e162a29fe8637b04002468e7b829938d473bb034d1070232a8d120a733296` | `[OBSERVED FACT]` |
| `Robot_GANTRY/_hdb` | 1,971,712 | `59071d2cc465a7e6a52c45de70e8c17b4b0c4c842825b7c8303fb274fdc9387a` | `[OBSERVED FACT]` |
| `Robot_GANTRY/projectdatalist.xml` | 32,964 | `5c696e72dc8ca71521ec6bd9bc2cacca0c6500e4d927e3d7dab3f267b43d9a8e` | `[OBSERVED FACT]` |
| `Robot_GANTRY/checkout.xml` | 11,079 | `3efdb2203e13614cb791dcd602e1ac3d64958654fa39b26f04f8ef694c358deb` | `[OBSERVED FACT]` |
| `Robot_GANTRY/dataprotection.xml` | 58,092 | `3dc1b7eaf61928e6ece06b577b9627c36b22ab677037e6cb1ab72407158ee0d6` | `[OBSERVED FACT]` |
| `Robot_GANTRY/history.xml` | 31,148 | `18f12f9ab835481790c20566ec9859d2678511ba496da58715a56a6af60d9c37` | `[OBSERVED FACT]` |
| `Robot_GANTRY/label.xml` | 372 | `38f3403c1b451abe65bd78b6ddad2c1386fbe0d275ff423b67ae9bf92e28938a` | `[OBSERVED FACT]` |
| `Robot_GANTRY/labellink.xml` | 394 | `c78a7bf3ff44bee2943d24afd87a6bce82c636bb7b9025a5af9aecfd243c32a7` | `[OBSERVED FACT]` |
| `Robot_GANTRY/securitylevel.xml` | 163,840 | `c5af25c453a76f2128e8bc9e62dbdd902eed0bb748809aeb1bdac2263231ccb5` | `[OBSERVED FACT]` |
| `Robot_GANTRY/storedhistory.xml` | 376 | `3da86ce4992d04520a7362157853df7d4f2082b05ebfd017a950cb676d21496b` | `[OBSERVED FACT]` |
| `Robot_GANTRY/user.xml` | 192,512 | `bfb3b7d1d84482b4471ebbbd305915988aa24c26035cdeff837a7b9d4cdf2602` | `[OBSERVED FACT]` |
| `Robot_GANTRY/Project.gd2` | 0 | `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855` | `[OBSERVED FACT]` |
| `Robot_GANTRY/_dup` | 0 | Locked by running GX Works2 process (PID 24656) | `[OBSERVED FACT]` |

### 1.2 Extracted Evidence Manifest (`Docs/READONLY_MITSUBISHI_EVIDENCE_20261106/`)

| Relative Path | Size (Bytes) | SHA-256 Checksum | Description |
|---|---:|---|---|
| `Tracking_Program_pou_stream20_verbatim.txt` | 5,203 | `cea18e0091ce53a0f4eff0522a66a2366cfce173ca00ad71bd3ad8870d650e97` | Full plain text Tracking ST source |
| `Tracking_Program_pou_stream20_numbered.txt` | 5,955 | `5b411caadd26f98682cecfd1b750170eea54aa9eef8c9990c0917b7e3d288f7c` | 150-line numbered Tracking ST |
| `MAIN_Program_pou_stream18_hexdump.txt` | 3,260 | `81b1e1dcb8096247fb30be61212d7c17ce15fda5a537fd01c2b5b91f1bf7151c` | 703-byte hexdump of MAIN program stream |
| `Param_wpa_stream21_hexdump.txt` | 3,624 | `eae228a079ebf634066466d6e8f46295a97ab3966740ad5ee78a6e4fde7ac60f` | 784-byte hexdump of PLC Parameter stream |
| `QD75D4_iut_stream26_strings.txt` | 2,506 | `837c6061c13fee0b05a2d99fd0ec592f2e9210d62015c67177a2609c4bec8dcd` | Extracted module labels from stream 26 |
| `STREAM_INVENTORY.txt` | 3,844 | `404947684acd4f6cada6eecc24e2832f64a291ad2d9fd2a94186ad9f734360ca` | 52-stream CFBF directory mapping |
| `GX_editor_screenshot_20261106_1141.png` | 525,824 | `08449f9ee1b1c492d7957661065b289acf15576a9c6fb821ca1e16c2e9a69633` | Lossless PNG screenshot of GX Works2 |
| `GX_editor_screenshot_OCR.txt` | 1,248 | `479b73794199fc40f607c3b28f67091c6ae904569a4da3d3a22d5766c464a060` | Windows OCR extracted text of editor |
| `MAIN_tsk_stream14_hexdump.txt` | 616 | `ffac512761798040f04a09caaf9d8735a7d8f3b5f0462bb7810648ece058c427` | Raw MAIN task stream (UTF-16 tokens TRUE/MAIN) |
| `Tracking_tsk_stream15_hexdump.txt` | 656 | `fc68576af90f4060664eb65ba30233dd1b2a9e00796692a6439599608c9e93f5` | Raw Tracking task stream (UTF-16 tokens TRUE/Tracking) |
| `DeviceAssignment_T_DeviceAssignment_schema.txt` | 541 | `3e1630f22887f033ae56fa00785581583b71d406cf48df873d04d1b2b8f00165` | ADODB result: table exists, 0 rows |
| `COMMENT_qcd_scan_note.txt` | 563 | `11bfef2b1e81e8f247791ebb72b06206213269e639a0c9d6424672c44d072d34` | COMMENT.qcd search result: no label map |
| `Tracking_res_stream13_hexdump_UNINTERPRETED.txt` | 25,417 | `5a171bb71d001e8c73d6f89d3eb2df152e9df3f5288a8b821a42252e620d20a5` | Raw Tracking resource bytes; NOT decoded |
| `MAIN_qdv_stream24_hexdump_UNINTERPRETED.txt` | 1,576 | `a5224997bcec0687b84d51235250fbcf025b4cd8386bd6acb9bb0109f419ceb7` | Raw MAIN.qdv bytes; NOT decoded |
| `EVIDENCE_README.md` | 1,405 | `91242d5d6f5eedbb8efafe0d214539491a9beae60cd6b8e5b321122dc535bfd8` | Integrity note; removed unsupported map |
| `decoders/cfb.py` | 3,932 | `5428e1806e8326ac0f54d915042fd7cd99d030862e9ea33b3c47591000c2368d` | Pure Python CFBF container extractor |
| `decoders/decode_main.py` | 857 | `168a1c65f4284c957a4e887bcd991998eadfd4ab1db6a30952f222a65c77ac66` | MAIN device-tag mapping helper (not a full opcode decoder) |
| `decoders/ocr.ps1` | 1,463 | `86b21268a06fe4a89167e86054636af2178ee8d89c71b4136e93c55df1700e79` | Windows.Media.Ocr automation script |

---

## 2. Editor State vs Disk State & Compilation Status

- **Running Application**: MELSOFT Series GX Works2 (`GD2.exe`, PID: 24656).
- **Window Title**: `MELSOFT Series GX Works2 E:\Orca\DATN\PLC\Mitsubishi\DATN_LINE\Robot_GANTRY - [[PRG]Write MAIN 132 Step]`.
- **Classification of `[PRG]Write`**: `[OBSERVED FACT]`  
  In GX Works2, `[PRG]Write` indicates the **Editor View Mode** (Write Mode `F2` vs Read Mode `Shift+F2`). It does **NOT** prove whether changes are compiled or uncompiled, nor does it prove whether memory matches disk.
- **Compilation Cleanliness**: `[UNVERIFIED]`  
  Offline compilation could not be executed programmatically because:
  1. Windows UI Automation (AX tree traversal) timed out at 120,000 ms traversing deep Win32/MFC MDI structures.
  2. Windows OS rejected background input activation for window handle 3147448 (`press fell back to takeover... Windows refused to activate the exact target window`).
  Therefore, syntax/compilation readiness is **unobserved and uncertified** from CLI tooling.
- **Saved Disk vs Live Editor Buffer Qualification**: `[QUALIFIED OBSERVATION]`  
  - In decoded saved disk bytecode (`stream_018.bin`), Rung 3 (H_HPR) writes `MOV K9002 G1500`, `MOV K9002 G1600`, and `MOV K9001 G1700`.
  - In the live editor screenshot / OCR text, Step 80 shows `HPR` and `H_HPR` rungs open with active comments and coil contacts. Any difference between saved disk stream and unwritten editor buffer remains qualified until an explicit File -> Save is performed in GX Works2.

---

## 3. Disassembled Actual MAIN Ladder (`MAIN.Program.pou`, Stream 18)

Extracted from `stream_018.bin` (703 bytes). Bytecode decoded candidates:

### Rung 1: Reset Error (Step 0..15)
- **Comment**: `Rest Error`
- **Candidate Logic**:
  ```text
  [LD M30] ---- [MOV K1 G1502]  (Axis 1 Error Reset: Cd.5 = 1)
           +--- [MOV K1 G1602]  (Axis 2 Error Reset: Cd.5 = 1)
           +--- [MOV K1 G1702]  (Axis 3 Error Reset: Cd.5 = 1)
           +--- [MOV K1 G1802]  (Axis 4 Error Reset: Cd.5 = 1)
  ```

### Rung 2: HPR (Machine OPR Start Number Selection) (Step 16..45)
- **Comment**: `HPR`
- **Candidate Logic**:
  ```text
  [LD M20] -- [ANI XE] -- [ANI XC] ---- [MOV K9001 G1500] (Axis 1 Cd.3 = 9001)
                                   +--- [MOV K9001 G1600] (Axis 2 Cd.3 = 9001)
                                   +--- [MOV K9001 G1700] (Axis 3 Cd.3 = 9001)
  ```
  *(Note: Gates check XE [Axis 3 Busy] and XC [Axis 1 Busy], but omit XD [Axis 2 Busy] and X0 [QD75 Ready])*.

### Rung 3: H_HPR (Fast OPR Start Number Selection) (Step 46..75)
- **Comment**: `H_HPR`
- **Candidate Logic**:
  ```text
  [LD M21] -- [ANI XC] -- [ANI XE] ---- [MOV K9002 G1500] (Axis 1 Cd.3 = 9002)
                                   +--- [MOV K9002 G1600] (Axis 2 Cd.3 = 9002)
                                   +--- [MOV K9001 G1700] (Axis 3 Cd.3 = 9001)
  ```

### Rung 4: Command Register Equality Echo -> Start Pulse (Step 76..105)
- **Candidate Logic**:
  ```text
  [LD M20] -- [AND= G1700 K9001] -- [AND= G1500 K9001] -- [AND= G1600 K9001] ---- [PLS M100]

  [LD M21] -- [AND= G1500 K9002] -- [AND= G1600 K9002] -- [AND= G1700 K9001] ---- [PLS M101]
  ```

### Rung 5: Positioning Start Signals (Step 106..132)
- **Comment**: `Start positon`
- **Candidate Logic**:
  ```text
  [LD M100] -- [ANI XC] -- [AND M110] ---- [OUT Y10]  (Axis 1 Positioning Start)
  [LD M100] -- [ANI XD] ------------------ [OUT Y11]  (Axis 2 Positioning Start)
  [LD M100] -- [ANI XE] ------------------ [OUT Y12]  (Axis 3 Positioning Start)
  ```

---

## 4. Engineering Analysis: Homing Rung Semantics & Safety

### 4.1 Role of Rungs 4 and 5: OPR Initiation vs Completion
- **Critical Clarification**: `[INFERENCE from decoded bytecode + QD75 conventions]`  
  In the QD75 module architecture:
  - Buffer memory `G1500` (Axis 1 `Cd.3`), `G1600` (Axis 2 `Cd.3`), and `G1700` (Axis 3 `Cd.3`) are **Positioning start data No.** registers. Writing `9001` or `9002` sets the command parameter for Machine OPR or Fast OPR.
  - Output coils `Y10`, `Y11`, and `Y12` are the **Positioning start signals** for Axes 1, 2, and 3.
  - Therefore, Rung 4 (`[AND= G1500 K9001] ... -> [PLS M100]`) followed by Rung 5 (`[LD M100] ... -> [OUT Y10]`) is the programmer's handshake pattern to **INITIATE / TRIGGER OPR MOTION** once the start number is confirmed written into buffer memory.
- **Risk of Erroneous Substitution**: `[CRITICAL SAFETY WARNING]`  
  - `M100` must **NOT** be labeled as a "false homing completion defect" or replaced with an OPR Complete condition (such as axis status flags).
  - If `M100` were gated by OPR Complete before energizing `Y10/Y11/Y12`, the PLC would wait for homing to complete before starting homing, creating a **PERMANENT START DEADLOCK**.
- **The Real Interlock Defect / Risk**: `[QUALIFIED OBSERVATION]`  
  The risk lies in **consumer semantics**: if any external system (TwinCAT, WPF, or Tracking ST) interprets `M100` as meaning "Gantry is now homed and stationary at zero", that assumption is invalid. `M100` merely indicates that the start pulse has been issued to `Y10..Y12`.

---

## 5. Primary Blocker: Axis 1 Start Deadlock between MAIN and Tracking

### 5.1 Decoded Logic Discrepancy
- **In `MAIN` Rung 5**:
  ```text
  [LD M100] -- [ANI XC] -- [AND M110] ---- [OUT Y10]
  ```
  `Y10` (Axis 1 Positioning Start) requires **BOTH `M100` AND `M110`** to be TRUE simultaneously.
- **In `Tracking` ST (Stream 20)**:
  - Line 95: In State 20 (Request Start), `bReq_Start_Y10 := TRUE;`.
  - Line 144: `M110 := bReq_Start_Y10 AND NOT Cmd_Cycle_Reset;`.
- **Resulting Blocker**: `[INFERENCE from decoded bytecode; requires GX list-view confirmation]`  
  - `M100` is generated **only** as a one-scan pulse (`PLS M100`) when HPR (M20) is active and buffer equality is met.
  - During normal tracking execution (State 20), `M20` is OFF, so `M100` is permanently FALSE.
  - Because `MAIN` places contact `M100` in series with `M110`, turning `M110` ON from Tracking ST **cannot energize `Y10`**.
  - `Tracking` will wait indefinitely at State 20 waiting for `X10` (Axis 1 Start Complete / Busy feedback), resulting in a **hard tracking freeze**.
  - This blocker depends on the decoded rung order `M100 -- ANI XC -- AND M110 -- OUT Y10`. Confirm the exact rung order in GX Works2 list view before acting.

---

## 6. Explicit Device Binding: BLOCKED / UNRESOLVED

### 6.1 What Was Actually Extracted
- `Tracking.Labels.lh` (`stream_019.bin`): contains variable names, data types, initial values, and comments. **No textual `AT %M...` / `AT %D...` device binding was recovered.** `[OBSERVED FACT]`
- `Global1.gh` (`stream_016.bin`): 58-byte header only, no global labels. `[OBSERVED FACT]`
- `DeviceAssignment.dat` (`stream_036.bin`): Microsoft Jet database. The database password was recovered as `ESCompiler` (Jet 4 header), but table `T_DeviceAssignment` contains **0 rows**. `[OBSERVED FACT]`
- `ProgramAnalysis.dat` (`stream_037.bin`) and `DebugInformation.dat` (`stream_038.bin`): Jet databases with 0 rows in their analysis/location tables. `[OBSERVED FACT]`
- `Tracking.res` (`stream_013.bin`, 5,622 bytes): compiled resource exists, but **no validated decoder was applied**. Device addresses must not be inferred from it. `[UNSUPPORTED / NOT DECODED]`

### 6.2 Consequence
- The actual label-to-device binding for `Target_X`, `Target_Y`, `Target_Z_Down`, `Speed_Approach`, `Speed_Sync`, `DeltaX_Sync`, `Target_Z_Safe`, `Cmd_Start_Vertex`, `Ack_Vertex_Done`, `Robot_Busy`, `Robot_In_Position`, `Robot_Alarm`, `Cmd_Cycle_Reset`, and `Valve_Output` is **UNDETERMINED**.
- The TwinCAT contract documents (`Session2_Contract_For_Session1.md`, `TWINCAT_MITSUBISHI_QD75_CONFIG_PENDING_20261021.md`) specify intended `D100..D114`, `M1000`, `M1001`, `M102..M105`. These are **contract requirements**, not proof that the GX project uses those addresses.
- **STATUS: BLOCKED** pending inspection of GX Works2 `Device Assignment` / Local Label properties. Do not claim compatibility or incompatibility until then.

### 6.3 Verified Source Facts (not device addresses)
- `Tracking.Program.pou` line 90: `TO(TRUE, 1, H0, 1500, 1);` writes `Cd.3 = 1` (Point 1 positioning start number), as the source states.
- `Tracking.Program.pou` line 144: `M110 := bReq_Start_Y10 AND NOT Cmd_Cycle_Reset;` — explicit intermediate `M110` feeds `MAIN`'s `Y10` rung (subject to that rung's exact decoded order).
- `Tracking.Program.pou` line 147: `Valve_Output := bValve_Timer_Run AND NOT Cmd_Cycle_Reset;` — `Valve_Output` is a symbolic label; its physical device is **unknown** from extracted evidence. The source contains no physical `Y25` reference.

---

## 7. Scan Program Execution Status (`Param.wpa`) — QUALIFIED

- **Binary observation**: `[OBSERVED FACT]`  
  At `stream_021.bin` offset `0x02e0`, the program execution entry contains:
  ```text
  02e0: 00 00 14 00 00 70 01 00 0e 00 4d 41 49 4e 20 20 20 20 ... [MAIN]
  ```
  The literal `Tracking` string does not appear anywhere in `stream_021.bin`.
- **Inference**: `[INFERENCE from proprietary binary structure]`  
  Only `MAIN` appears in the hand-parsed Program Setting record. This is not a substitute for the GX Works2 dialog.
- **Task evidence**: `[QUALIFIED OBSERVATION]`  
  `Tracking.tsk` (`stream_015.bin`, 120 bytes) contains the same structural pattern as `MAIN.tsk`: UTF-16 `TRUE` plus program name `Tracking`. This indicates a task binding entry exists, but does not prove the CPU executes it when `Tracking` is absent from the simple scan list.
- **Conclusion**: Execution of `Tracking` on the Q06UDEH remains **UNVERIFIED** until confirmed in GX Works2 `PLC Parameter -> Program Setting` and by observing the CPU.

---

## 8. QD75 Intelligent Function Module Configuration (`stream_026.bin`)

- **Stream Metadata**: Size 65,822 bytes, title `QD75D4_2026281006F87B2.iut`.
- **Observed Sub-structures**: `Parameter_...`, `Positioning_Axis_#1_Data...`, `Auto_Refresh_...`, `SwitchSettingData`.
- **Axis Unit Setting (mm vs Pulse)**: `[UNVERIFIED from CLI]`  
  - Tracking ST lines 53..61 validate target coordinates up to `1,800,000` and speeds via `Speed_Approach`.
  - These numeric limits are consistent with `0.1 µm` units only if QD75 Basic Parameter 1 is configured accordingly. The actual unit enumeration in `stream_026.bin` was not decoded.

---

## 9. Summary of Concrete, Qualified Blockers

1. **Explicit Device Binding — BLOCKED**:
   - `T_DeviceAssignment` has 0 rows; local label stream has no textual `AT` bindings; `Tracking.res` was not decoded.
   - WPF/TwinCAT compatibility with `D100..D114` / `M1000..M1001` is **UNDETERMINED**. Inspect GX Works2 Device Assignment / Local Label properties.
2. **`Y10` Start Condition — candidate, needs GX list view**:
   - The saved-disk bytecode candidate for `MAIN` Rung 5 places `M100` in series with `M110` before `OUT Y10`.
   - If confirmed, `Tracking`'s `M110` cannot start Axis 1 during normal tracking because `M100` is a one-scan homing pulse. Do not modify until the GX list view is checked.
3. **Scan/Task Execution — qualified**:
   - `Param.wpa` suggests only `MAIN`; `Tracking.tsk` shows a `TRUE` task entry for `Tracking`. CPU execution must be confirmed in GX.
4. **Valve Output Mapping — unknown**:
   - `Valve_Output` is a symbolic label; no physical `Y20`/`Y25` mapping was recovered. Do not claim a specific physical coil.
5. **Offline Rebuild — unobserved**:
   - Compilation status was not verified from CLI. `[PRG]Write` alone is editor mode, not proof of uncompiled/unsaved changes.
