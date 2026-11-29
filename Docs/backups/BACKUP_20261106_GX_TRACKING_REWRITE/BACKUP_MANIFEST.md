# Backup Manifest: GX Works2 Robot_GANTRY Project
**Date:** 2026-11-06  
**Scope:** Pre-edit snapshot of `PLC/Mitsubishi/DATN_LINE/Robot_GANTRY` prior to Tracking ST rewrite and MAIN Y10 inspection/modification.  
**Source Path:** `E:\Orca\DATN\PLC\Mitsubishi\DATN_LINE\Robot_GANTRY`  
**Destination Path:** `E:\Orca\DATN\Docs\BACKUP_20261106_GX_TRACKING_REWRITE\Robot_GANTRY`  
**Workspace Link:** `E:\Orca\DATN\PLC\Mitsubishi\DATN_LINE\projectlist.xml` -> `E:\Orca\DATN\Docs\BACKUP_20261106_GX_TRACKING_REWRITE\projectlist.xml`

---

## IMPORTANT CAVEAT: In-Memory / Unsaved Buffer Status
- GX Works2 (PID `24656`, `GD2.exe`) was active and running with `E:\Orca\DATN\PLC\Mitsubishi\DATN_LINE\Robot_GANTRY` open during this copy.
- In GX Works2 architecture, open editor tabs (such as the active `Tracking [PRG] Program [ST]` editor tab) hold modifications in volatile memory / unsaved application buffers until explicitly compiled/saved (`Project -> Save` or `F4 / Shift+F4 / Ctrl+S`).
- The backed-up compound document storage `_hdb` (1,971,712 bytes) reflects the persisted state on disk as of last filesystem write (timestamp `2026-10-27 13:22:27`). Any unsaved edits in active GX Works2 tabs are **not** present in `_hdb` on disk.
- The 0-byte file `_dup` is an exclusive-lock sentinel maintained by `GD2.exe` while the project is open (Win32 `ERROR_SHARING_VIOLATION` code 32). It is omitted from copy because it only denotes the active process lock.
- **Live-buffer cross-check (2026-11-06):** The live `Tracking` ST editor (`RichEdit20W` HWND `1773046`) was read with `WM_GETTEXT` (5,070 chars, SHA-256 UTF-16LE `A856CD1EDD0BAD8A750E9F7B8CFBD97C381218C21079962695841A001AABB12A`). It matches the `_hdb` stream-20 text byte-for-byte after trimming trailing NUL padding, so no unsaved Tracking ST difference was detected at capture time. This does not certify unsaved state in other tabs.

---

## SHA256 Hash Manifest

| Filename | Size (Bytes) | Last Modified (Local) | SHA256 Hash |
| :--- | :--- | :--- | :--- |
| `Robot_GANTRY/Project.gd2` | 0 | 2026-10-27 13:22:27 | `E3B0C44298FC1C149AFBF4C8996FB92427AE41E4649B934CA495991B7852B855` |
| `Robot_GANTRY/_hdb` | 1,971,712 | 2026-10-27 13:22:27 | `59071D2CC465A7E6A52C45DE70E8C17B4B0C4C842825B7C8303FB274FDC9387A` |
| `Robot_GANTRY/checkout.xml` | 11,079 | 2026-11-06 10:56:10 | `3EFDB2203E13614CB791DCD602E1AC3D64958654FA39B26F04F8EF694C358DEB` |
| `Robot_GANTRY/dataprotection.xml` | 58,092 | 2026-10-27 13:22:27 | `3DC1B7EAF61928E6ECE06B577B9627C36B22AB677037E6CB1AB72407158EE0D6` |
| `Robot_GANTRY/history.xml` | 31,148 | 2026-10-27 13:22:27 | `18F12F9AB835481790C20566EC9859D2678511BA496DA58715A56A6AF60D9C37` |
| `Robot_GANTRY/label.xml` | 372 | 2026-10-27 11:59:43 | `38F3403C1B451ABE65BD78B6DDAD2C1386FBE0D275FF423B67AE9BF92E28938A` |
| `Robot_GANTRY/labellink.xml` | 394 | 2026-10-27 11:59:43 | `C78A7BF3FF44BEE2943D24AFD87A6BCE82C636BB7B9025A5AF9AECFD243C32A7` |
| `Robot_GANTRY/projectdatalist.xml` | 32,964 | 2026-10-27 13:22:27 | `5C696E72DC8CA71521EC6BD9BC2CACCA0C6500E4D927E3D7DAB3F267B43D9A8E` |
| `Robot_GANTRY/securitylevel.xml` | 163,840 | 2026-10-27 11:59:43 | `C5AF25C453A76F2128E8BC9E62DBDD902EED0BB748809AEB1BDAC2263231CCB5` |
| `Robot_GANTRY/storedhistory.xml` | 376 | 2026-10-27 11:59:43 | `3DA86CE4992D04520A7362157853DF7D4F2082B05EBFD017A950CB676D21496B` |
| `Robot_GANTRY/user.xml` | 192,512 | 2026-10-27 13:22:27 | `BFB3B7D1D84482B4471EBBBD305915988AA24C26035CDEFF837A7B9D4CDF2602` |
| `projectlist.xml` | 1,026 | 2026-10-27 13:46:13 | `6A2E162A29FE8637B04002468E7B829938D473BB034D1070232A8D120A733296` |
| `Tracking_live_editor_buffer.txt` | 5,188 | 2026-11-06 (Live) | `49418B979EE50DDC42969754D5613E47990FC5A8520A9CB80C5BA1A6C10F51FB` |

---

## Live Evidence Screenshots
- `GX_GANTRY_foreground_tracking.png`: Window `3147448` in foreground with `Tracking [PRG] Program [ST]` active.
- `expanded_scan_program.png`: Project tree showing `Scan Program` contains `MAIN`.
- `expanded_no_exec_type.png`: Project tree showing `No Execution Type` contains `Tracking`.
- `expanded_standby.png`: Project tree showing `Standby Program` and `Fixed Scan Program` are empty.
