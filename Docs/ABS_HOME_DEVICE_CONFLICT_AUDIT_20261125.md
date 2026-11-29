# ABS_Home — Device Conflict Audit (2026-11-25)

Read-only audit. No GX Works2, no PLC, no project/CSV modification. This report is the only file written.
Scope: prove no program other than `ABS_Home` uses `D3000..D3095`, `D6144..D12287`, `M4096..M8191`, `M111..M114`, `M120..M123`, `M129..M131` before latching D3000 and clearing the auto-assign pools.

## 1. Method and coverage

- Real text greps over the exact tokens (`D3000`, `D3095`, `D6144`, `D12287`, `M4096`, `M8191`, `M111..M114`, `M120..M123`, `M129..M131`, `awCfg`) plus a case-sensitive `[DM]digits` tokenizer that classified every device literal by range. 68 files scanned: `PLC/Mitsubishi/*.st|*.txt|*.csv`, `PLC/Mitsubishi/_backup_*/*`, `PLC/Mitsubishi/DATN_LINE/**/*.xml`, `PLC/TwinCAT/**` text files.
- Encodings auto-detected: `.st`/`.txt` = UTF-8/ASCII; all `*_labels*.csv` and `ABS_Home_device_comments.csv` = UTF-16LE + BOM; GX `.xml` = ASCII/UTF-8.
- Excluded by instruction: `_scratch\`, `.git\`. `_hdb` binaries are out of scope (see §5). `TwinCAT` was searched only for Mitsubishi `D`/`M` literals: **0 hits**.
- Not a device source: `PLC/Mitsubishi/D3000_96.gwm` is an ASCII monitor template (`[DeviceBufferMemoryAllMonitor]`, `Points=1`, `DeviceNameList=D3000,SM400`, line 8). It monitors D3000; it is not logic.

### What can and cannot be proven from text

| Project/POU | In Robot_SCARA project (`projectdatalist.xml`) | Text source available | Device usage provable from text |
|---|---|---|---|
| `ABS_Home` | yes (`ABS_Home.Program.pou`, L705) | yes (`ABS_Home.st`) | **yes** |
| `MAIN` / `MAIN1` | yes (`MAIN.res` L159, `MAIN1.res` L663) | only the IL snippet `ABS_QD75_Restore_MAIN.txt` | **no — binary only** |
| `POU_01` | yes (`POU_01.Program.pou`, L215) | **no source** | **no — CHUA XAC MINH** |
| `Conveyor` | yes (`Conveyor.Program.pou`, L747) | yes (`Conveyor.st`) | **yes** (uses only local labels + `U10\G…` BFM) |
| `ABS_QD75_Restore` | **no** (absent from `projectdatalist.xml` and `history.xml`) | yes (`ABS_QD75_Restore.st`) | reference-only, not in this PLC |
| `Tracking_4V_QD62` / `Track_Encoder` / `Track_Geometry` | **no** (absent from Robot_SCARA project) | yes | belong to `Robot_GANTRY` project |

`Robot_SCARA/label.xml` (372 B) contains only `D_DBVersion`; `labellink.xml` is likewise empty. GX local-label device assignments are **not** stored in the text XML — they live in `_hdb` (`*.Labels.lh`). Therefore the definitive cross-check is a GX cross-reference, not file text.

Scan registration per `Docs/ABS_HOME_DEPLOY_STATUS_20261125.md:100-105`: `MAIN1 -> ABS_Home`, `MAIN -> Task_01 -> POU_01`. `Conveyor` is a project POU but not in that scan chain (also `Docs/CCLINK_INVERTER_CONVEYOR_20261112.md:180`).

## 2. Range conflict table

| Range | Files that reference it (text) | Conflict? | Risk if we latch / clear |
|---|---|---|---|
| `D3000..D3095` | **ABS_Home** (owner): `ABS_Home.st` comments L19,20,28,34; `awCfg` used L194+; label `ABS_Home_labels_4sta_20261123.csv:143` (`"D"`/`"3000"`); `ABS_Home_device_comments.csv:2-97` (comments). **Reference-only:** `ABS_QD75_Restore.st:7,8,14,20` + `ABS_QD75_Restore_labels.csv:123` (POU absent from project). **Non-logic:** `D3000_96.gwm:8`. | **No** in text | Latch is safe; no other program declares a device there. Only ABS_Home reads/writes it (`awCfg`). Reference POU and comment/monitor files add no logic. |
| `D6144..D12287` | **0 explicit references** in any `.st/.txt/.csv/xml` (code or comments). Docs only: `ABS_HOME_MEMORY_MAP_20261125.md:11`, `ABS_HOME_LOAD_CHECKLIST_20261125.md:62`. Implicit use: every POU's auto-assigned word VARs, incl. ABS_Home's `D12159..D12287` per `ABS_CONTINUOUS_POLL_20261114.md:85`. | **No explicit use** | Clear is safe by design: pool is non-latched VAR scratch (MEMORY_MAP §6). It resets scratch of **all** POUs, not just ABS_Home. No overlap with latched `D3000..D3095`. |
| `M4096..M8191` | **0 explicit references** in text. Docs only: `ABS_HOME_MEMORY_MAP_20261125.md:12`, `ABS_HOME_LOAD_CHECKLIST_20261125.md:63`. Implicit: auto-assigned BOOL VARs, incl. `M8160..M8191` per `ABS_CONTINUOUS_POLL_20261114.md:86`. | **No explicit use** | Clear is safe by design (non-latched bit scratch). Interface coils `M111..M131` are `< M4096`, so they are **not** touched. Resets all POUs' bit VARs. |
| `M111..M114` | **ABS_Home** owner: `ABS_Home.st:103-106,182-185,414-417,722-725,737-740,744-747,841-844,1294-1297,1853-1862,1881-1884,1952-1955,1967-1970`. **Reference:** `ABS_QD75_Restore.st` (not in project). **Intended consumer:** `ABS_QD75_Restore_MAIN.txt:1-14` (`LD M111..114 -> OUT Y10..Y13`, to be added to MAIN). Comments in `ABS_Home_device_comments.csv`. | **No** (consumer is intentional) | None for latch/clear. MAIN is the intended reader; no writer other than ABS_Home in this project. |
| `M120..M123` | **ABS_Home** owner: `ABS_Home.st:107-109,352-353,411-413,425-427,490-492,602-604,705-707,838-840,867-869,948-950,1291-1293`. **Reference:** `ABS_QD75_Restore.st:75-77,327-328,…` (not in project). **OTHER project (`Robot_GANTRY`):** `Track_Encoder.st:20-21` writes `M120`/`M121`; `Track_Geometry.st:14,17` writes `M122`; `Tracking_4V_QD62.st:91,125,288,294` reads `M120/M121/M122`. | **Yes, cross-project collision risk** | Does **not** affect latching D3000 or clearing `M4096+`. It does affect running ABS_Home if `Robot_GANTRY`/`TRACKING` is ever downloaded/executed on the same CPU: M120 = "ABS done" vs "QD62 ready", M121 = "ABS fault" vs "QD62 fault", M122 = "ABS busy" vs "tracking valid". |
| `M129..M131` | **ABS_Home** only: `ABS_Home.st:142-147` (edges), L37-40 comments; `ABS_Home_device_comments.csv`. Reference `ABS_QD75_Restore.st`. | **No** | None. Outside both auto pools. |

### Cross-project M120..M122 evidence (the one real stop-check)

- `Docs/ABS_REAL_BENCH_RUN_2_20261112.md:16` records the PLC program list as `MAIN1, MAIN, TRACKING, ABS_HOME, CONVEYOR` and notes execution type is `CHUA XAC MINH`.
- `Docs/GANTRY_TRACKING_4V_QD62_20261124.md:115-116`: in `Robot_GANTRY`, current scan is `MAIN` only; `Tracking` exists but is **not registered** in Program Setting.
- Current Robot_SCARA scan (2026-11-25) has no `TRACKING` (`ABS_HOME_DEPLOY_STATUS_20261125.md:100-105`), so the collision is **not active today**; it becomes real if `Robot_GANTRY`/`TRACKING` is downloaded to the same CPU or merged. Marked `CHUA XAC MINH`.

## 3. Verdicts

### 3.1 Latch `D3000..D3095` — **SAFE, conditional on one GX check**

- Text evidence: the only logic that owns the range is `ABS_Home` (`awCfg`, explicit `"D"`/`"3000"` in `ABS_Home_labels_4sta_20261123.csv:143`). `Conveyor.st`, all `ABS_Read_*`, all `Track_*`, `ABS_QD75_Restore_MAIN.txt` and TwinCAT have **0** references to any D in `D3000..D3095`.
- `ABS_QD75_Restore` (the duplicate `D3000` label CSV) is **not a POU in Robot_SCARA** (`projectdatalist.xml`/`history.xml` contain no `QD75_Restore`), so it cannot claim D3000 in this PLC.
- Residual uncertainty: `POU_01` and MAIN/MAIN1 have no text source (`POU_01.Program.pou` exists at `projectdatalist.xml:215`; binary `_hdb` out of scope). If either references D3000..D3095, latching is unsafe — but nothing in the repo suggests it.
- Required check before writing Parameter: GX Works2 → `Find/Replace → Cross Reference` (or `Search → Cross Reference`), device `D3000`, range `D3000..D3095`, **Target = All programs (ABS_Home, Conveyor, POU_01, MAIN, MAIN1)**. Expected result: only `ABS_Home` (and optionally only comments). Any hit in `POU_01`/`MAIN`/`Conveyor` → **stop**, do not latch.

### 3.2 Clear `D6144..D12287` + `M4096..M8191` — **SAFE by design, conditional on the same GX check**

- Text evidence: **0 explicit references** to any word in either pool across all `.st/.txt/.csv/.xml` sources. No `D6144`, `D12287`, `M4096`, or `M8191` literal exists in code or CSV.
- Design evidence: `ABS_HOME_MEMORY_MAP_20261125.md:10-13` and §6 define both pools as non-latched (`VAR_RETAIN(Latch1)` OFF) auto-assign scratch shared by `MAIN, MAIN1, POU_01, Conveyor, ABS_Home`; `D3000..D3095` is explicit and outside the pool. `ABS_HOME_LOAD_CHECKLIST_20261125.md:59-65` prescribes exactly these two ranges.
- Consequence to accept: clearing resets **all** POUs' local VAR scratch, not only ABS_Home. Concretely, `Conveyor.st:7-8` says `RefreshVerified/ConfigVerified/SetpointVerified/UseSetpoint` are FALSE by default and set from Watch during commissioning — after a pool clear they return to FALSE and must be re-armed. `AxisMax`/`wBfm`/`bInit` are re-initialized at first scan in ABS_Home (`ABS_HOME_MEMORY_MAP` §7). This is intended, not a device conflict.
- Required check: GX cross-reference for `D6144..D12287` and `M4096..M8191` with **All programs**; expected 0 explicit hits. Also confirm in `PLC Parameter > Device/Label Automatic-Assign Setting` that the word/bit pool bases really are `D6144`/`M4096` (the doc quote traces to a `_scratch` file outside this audit's allowed sources, so this audit did not re-verify the boundaries). Do **not** clear `D3000..D3095`, and do not use "Clear device memory"/format.

### 3.3 Not safe to ignore (separate from the two actions)

`M120..M123` is written by `ABS_Home` and by `Robot_GANTRY`'s `Track_Encoder.st`/`Track_Geometry.st`, and read by `Tracking_4V_QD62.st`. Latching/clearing does not touch these coils, but if `TRACKING`/`Robot_GANTRY` is executed on the same CPU as ABS_Home, both programs drive M120/M121/M122 with different meanings. Evidence: `Track_Encoder.st:20-21`, `Track_Geometry.st:14,17`, `Tracking_4V_QD62.st:91,125`, and the historical PLC program list `Docs/ABS_REAL_BENCH_RUN_2_20261112.md:16`. Current scan (`ABS_HOME_DEPLOY_STATUS_20261125.md:104-105`) does not execute Tracking, so this is `CHUA XAC MINH`, not an active conflict.

## 4. `CHUA XAC MINH` — binary-only programs

`POU_01` (in scan via `MAIN -> Task_01 -> POU_01`) and the `MAIN`/`MAIN1` ladder have **no source text** in the repo. `Robot_SCARA/_hdb` is a 2.5 MB binary and is explicitly out of scope; `label.xml` is empty, so GX text cannot list their device use. Their device usage **cannot be fully resolved from source text**.

Operator must run, in GX Works2 on `DATN_LINE\Robot_SCARA`, with all programs selected:

1. `Search/Replace → Cross Reference` (Ctrl+Shift+F) for `D3000` (range `D3000..D3095`), `D6144..D12287`, `M4096..M8191`, `M111..M131` — check every program, especially `POU_01`, `MAIN`, `MAIN1`.
2. `Online → Monitor → Device Batch Monitor` (CPU in STOP) read `D3000..D3095`, `D6144..D12287`, `M4096..M8191` to confirm current contents before write/clear.
3. `PLC Parameter → Device/Label Automatic-Assign Setting` to confirm pool bases; `PLC Parameter → Device/Latch` to confirm only `D3000..D3095` is latched.
4. `Online → Monitor → Program List` to confirm which programs actually execute (Execution Count), i.e. whether `TRACKING` is still present/executed.

## 5. Notes

- `_hdb` (both `Robot_SCARA` and `Robot_GANTRY`) contains strings such as `__LD12287`, `awCfg`, `__LM120`. These are binary artifacts and are **not** decoded or used as evidence here; per instruction the binary is out of scope.
- `D3000_96.gwm` line 8 `DeviceNameList=D3000,SM400` is a 1-point device monitor template; it neither reads nor writes logic. It confirms the D3000 base but is not a user of the range.
- `ABS_Home_device_comments.csv` (107 data rows) assigns GX device comments to D3000..D3095 and M111..M131. Comments only; no logic.
- The auto-assign pool is shared. Clearing it is not a no-op for other POUs: any commissioning flag stored in a local VAR returns to its FALSE default.

## 6. Bottom line

- **Latch `D3000..D3095`: YES, safe from all available text.** One owner (`ABS_Home`), explicit in the authoritative CSV; reference/comment/monitor files only. Run the GX all-program cross-reference first.
- **Clear `D6144..D12287` and `M4096..M8191`: YES, safe by design.** 0 explicit references anywhere in text; documented non-latched auto-assign scratch. Run the GX all-program cross-reference first; accept that all POUs' VAR scratch (including Conveyor's commissioning flags) resets.
- **Stop-check that is not about these two actions:** M120..M122 are shared with `Robot_GANTRY` tracking sources. Do not run ABS_Home and TRACKING/Robot_GANTRY on the same CPU until resolved. `CHUA XAC MINH` for `POU_01`/`MAIN` binary logic.
