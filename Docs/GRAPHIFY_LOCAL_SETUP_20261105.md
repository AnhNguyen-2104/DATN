# GRAPHIFY LOCAL SETUP CHECKPOINT (PRE-INSTALLATION BASELINE)

- **Date & Timestamp**: 2026-11-05 17:06:25 +07:00
- **Repository Root**: `E:/Orca/DATN`
- **Active Git Branch**: `backup/datn-full-source-20261021`
- **HEAD Commit**: `9db873bd2c75960bec99addf5ed0a7e25f7ada0b`
- **Phase**: Pre-change Documentation & Backup Baseline (Zero-Mutation Stage)

---

## 1. Status Notice & Safety Invariant

### 1.1 Historical pre-install baseline (before Steps 4-5)
**CRITICAL BASELINE NOTE**: No Graphify installation, package installation, virtual environment setup, `.gitignore` edit, `AGENTS.md` edit, or repository configuration modification has occurred yet.
All hardware interaction, PLC interaction (TwinCAT ADS / Mitsubishi PLC-Q), and production/runtime execution are strictly disallowed and untouched.

### 1.2 Current Post-Install Status (after Steps 4-5)
Installation is now complete: `graphifyy==0.9.102` is locally installed in `E:/Orca/tools/` with project skill at `.agents/skills/graphify/` and external cache at `E:/Orca/DATN_GRAPHIFY_CACHE/`. Existing `AGENTS.md`, `.gitignore`, `PROJECT_INDEX.md`, PLC projects, and runtime releases remain strictly untouched.

---

## 2. Byte-Exact Backup Archive

A clean pre-change snapshot was created in `Docs/BACKUP_20261105_GRAPHIFY_SETUP/` before any project mutations:

| Source File | Backup Destination | SHA-256 Checksum | Byte Size |
|---|---|---|---|
| `AGENTS.md` | `Docs/BACKUP_20261105_GRAPHIFY_SETUP/AGENTS.md` | `A75DF9EE1135D4581F9176777113D2F254AA435E92F2E1494A9EFAA245327875` | 9,855 bytes |
| `.gitignore` | `Docs/BACKUP_20261105_GRAPHIFY_SETUP/.gitignore` | `31B1459D058BCF51238C995508F02380449E2E9ECC914754586FFD9AB7B620D9` | 1,774 bytes |
| `PROJECT_INDEX.md` | `Docs/BACKUP_20261105_GRAPHIFY_SETUP/PROJECT_INDEX.md` | `A3B13135C6BE3C25E29EE7A92A8D460C1C84F809552EFC3C3587158E7CA7DF20` | 10,749 bytes |

*Note: Existing project skill `.agents/skills/graphify` was checked and verified absent (`Test-Path .agents/skills/graphify` returned `False`). If it had existed, it would have been preserved without overwriting.*

---

## 3. Current Git Status & Dirty Path Inventory

All existing uncommitted modifications (14 unstaged modified files and pre-existing 25 untracked files/directories at baseline) represent active user work (Camera 2 offline pipeline, conveyor calibration reset fix, GigE NIC/filter configurations, and Mitsubishi workspace trees) and MUST be strictly preserved without reset or overwrite:

### 3.1 Unstaged Tracked Changes (14 files)
- `M AGENTS.md`
- `M App/Tests/Program.cs`
- `M App/Tests/Tests.csproj`
- `M App/Vision/Dashboard.cs`
- `M App/Vision/MainWindow.xaml`
- `M App/Vision/MainWindow.xaml.cs`
- `M App/Vision/StationDashboards.cs`
- `M App/Vision/StationOverview.cs`
- `M App/Vision/Vision/CameraSlotModel.cs`
- `M App/Vision/Vision/HikDirectIpCamera.cs`
- `M App/Vision/Vision/LineInterlock.cs`
- `M App/Vision/Vision/StationCameraController.cs`
- `M PLC/TwinCAT/DATN/DATN.tsproj`
- `M PROJECT_INDEX.md`

### 3.2 Untracked Files and Directories (Pre-existing 25 Baseline Entries)
- `?? App/Vision/Vision/Camera2Pipeline.cs`
- `?? App/Vision/Vision/OfflineTrayAllocator.cs`
- `?? Docs/BACKUP_20261104_CONVEYOR_CALIBRATION_RESET_FIX/`
- `?? Docs/BACKUP_20261105_CAM2_OFFLINE_PIPELINE/`
- `?? Docs/CAM2_OFFLINE_TRAY_PIPELINE_20261105.md`
- `?? Docs/CAMERA_GIGE_BINDINGS_20261028_141638.json`
- `?? Docs/CAMERA_NIC_BASELINE_20261028_132716.json`
- `?? Docs/CAMERA_VENDOR_STATION_REMAP_20261104.md`
- `?? Docs/CONVEYOR_CALIBRATION_MODE_20261101.md`
- `?? Docs/FIX_ETHERNET3_GIGE_20261028.ps1`
- `?? Docs/FIX_NIC2_GIGE_20261028.ps1`
- `?? Docs/FLOWCHART_20261104/`
- `?? Docs/HIK_FILTER_BASELINE_20261028.json`
- `?? Docs/HIK_FILTER_ISOLATION_20261028.ps1`
- `?? Docs/MVS_LocalConfig_backup_20261028_190859.ini`
- `?? Docs/NIC2_PRE_FIX_20261028_190318.json`
- `?? Docs/REMOVE_NIC2_OLD_ALIAS_20261028.ps1`
- `?? Docs/START_HIK_IP_CONFIG_RUNTIME_20261028.cmd`
- `?? Docs/START_MVS_CAMERA_RUNTIME_20261028.cmd`
- `?? Docs/TEST_CAMERA_GIGE_FILTERS_20261028.ps1`
- `?? Docs/camera_slots_BEFORE_VENDOR_FIX_20261028_1936.json`
- `?? Docs/diagnose_mvs_packets_20261028.py`
- `?? PLC/Mitsubishi/DATN_LINE/`
- `?? PLC/Mitsubishi/workspacelist.xml`

---

## 4. Executed Graphify Architecture & Scoped Integration Plan

### 4.1 CLI Version Pinning
- **Pinned Version**: Official package `graphifyy==0.9.102` while CLI command remains `graphify` (strictly local CLI execution, installed in isolated venv without polluting system Python or mutating global settings).

### 4.2 Project Skill `.agents/skills/graphify`
- Installed project skill location: `.agents/skills/graphify`.
- **Condition**: Installed only after upstream audit confirmation that no configuration edits or side-effects are performed by Graphify.
- **Rule**: No automatic or global agent config overwrite; `AGENTS.md` shall NOT be modified by Graphify tooling.

### 4.3 Output Location Outside Repository
- Primary cache/output target: `E:/Orca/DATN_GRAPHIFY_CACHE` (located outside the repository on drive E:).
- Drive `E:` has ~398 GB free space (94% free), whereas system drive `C:` has only ~20 GB free (96% utilized). Storing outputs on `E:` avoids consuming precious OS drive capacity and guarantees zero contamination of the git working tree.

### 4.4 Excluded & Protected Boundaries
- **No AGENTS.md edits**: Top-level `AGENTS.md` is strictly human/parent controlled.
- **No PLC mutation**: `PLC/TwinCAT/` and `PLC/Mitsubishi/` logic and project files remain untouched.
- **No binary/release crawls**: Traversal must exclude `Release/`, `ReleaseCandidate/`, `Runtime/`, `bin/`, `obj/`, `_Boot/`, `_CompileInfo/`, `_Libraries/`, `.tmc`, `.compileinfo`.
- **No backup crawls**: Exclude `Docs/BACKUP*` and `Docs/WPF_BACKUP*` from graph indexing to prevent code duplication anomalies.
- **No hardware execution**: ADS runtime, physical conveyor, cameras, and PLC hardware are disconnected from graph operations.

---

## 5. Execution Timeline & Operation Ordering

1. **Step 1 (Completed)**: Read-only inventory of repo, environment tools, candidate scopes, and sensitive paths.
2. **Step 2 (Completed)**: Byte-exact backup of `AGENTS.md`, `.gitignore`, `PROJECT_INDEX.md` into `Docs/BACKUP_20261105_GRAPHIFY_SETUP/`.
3. **Step 3 (Completed)**: Pre-installation checkpoint recording (`Docs/GRAPHIFY_LOCAL_SETUP_20261105.md`).
4. **Step 4 (Completed)**: Upstream audit completed regarding CLI flags, isolated environment creation, and graphify behavior.
5. **Step 5 (Completed)**: Isolated environment setup on drive E: and strictly scoped local graph indexing completed.

---

## 6. Post-Installation Verification & Final Graph Artifacts

- **Completion Timestamp**: 2026-11-05 17:15:00 +07:00
- **Execution Mode**: Strictly local, isolated offline runner on Drive E:
- **Zero-Token Static Extraction**: 0 input tokens, 0 output tokens (no LLM backend invoked)

### 6.1 Pinned Binaries & Runtime Environments
- **Pinned Package**: `graphifyy==0.9.102`
- **CLI Executable Path**: `E:/Orca/tools/uv-bin/graphify.exe`
- **MCP Executable Path**: `E:/Orca/tools/uv-bin/graphify-mcp.exe`
- **CPython 3.12 Runtime**: `E:/Orca/tools/python/cpython-3.12-windows-x86_64-none/python.exe` (CPython 3.12.16)
- **Isolated Tool Environment**: `E:/Orca/tools/uv-tools/graphifyy/` (isolated from system PATH and msys64 Python)
- **Installed Project Skill Path**:
  - Main Skill: `.agents/skills/graphify/SKILL.md`
  - Version Record: `.agents/skills/graphify/.graphify_version` (`0.9.102`)
  - Reference Guides: `.agents/skills/graphify/references/` (9 reference files)
  - *No global platform install hooks were executed; parent-controlled `AGENTS.md` and `.gitignore` remain completely unmodified.*

### 6.2 External Output Directory
- **Graph & Cache Directory**: `E:/Orca/DATN_GRAPHIFY_CACHE/`
- **Graphify Output Directory**: `E:/Orca/DATN_GRAPHIFY_CACHE/graphify-out/`
  - `graph.json` (2,931,277 bytes): Complete node/edge graph data
  - `graph.html` (2,631,098 bytes): HTML visualization (requires external unpkg.com JS when opened)
  - `GRAPH_REPORT.md` (20,921 bytes): Structural analysis and community report
  - `manifest.json` (9,330 bytes): File modification times and hashes
  - `.graphify_analysis.json` (190,333 bytes): Cohesion and centrality analysis
  - `.graphify_build.json` (285 bytes): Active exclusion list and code-only flag
  - `.graphify_root`: Anchored to `E:\Orca\DATN`

### 6.3 Exact Exclude Filters from `.graphify_build.json`
The extraction strictly enforced the exclusion of sensitive, heavy, compiled, and backup directories via 19 pattern filters:
1. `Docs/**`
2. `PLC/**`
3. `Release/**`
4. `ReleaseCandidate/**`
5. `Runtime/**`
6. `**/bin/**`
7. `**/obj/**`
8. `**/Backups/**`
9. `**/backup/**`
10. `**/*.pfx`
11. `**/*.p12`
12. `**/*.key`
13. `**/*.pem`
14. `**/*.env*`
15. `**/*.bmp`
16. `**/*.jpg`
17. `**/*.png`
18. `**/*.mp4`
19. `**/*.avi`

### 6.4 Usable PowerShell & Shell Execution Commands

#### A. Scoped Local Extraction (Zero-Token AST Code-Only Run)
```powershell
$env:GRAPHIFY_BACKEND = "none"
& 'E:\Orca\tools\uv-bin\graphify.exe' extract 'E:\Orca\DATN' `
  --out 'E:\Orca\DATN_GRAPHIFY_CACHE' `
  --code-only `
  --no-cluster `
  --exclude 'Docs/**' `
  --exclude 'PLC/**' `
  --exclude 'Release/**' `
  --exclude 'ReleaseCandidate/**' `
  --exclude 'Runtime/**' `
  --exclude '**/bin/**' `
  --exclude '**/obj/**' `
  --exclude '**/Backups/**' `
  --exclude '**/backup/**' `
  --exclude '**/*.pfx' `
  --exclude '**/*.p12' `
  --exclude '**/*.key' `
  --exclude '**/*.pem' `
  --exclude '**/*.env*' `
  --exclude '**/*.bmp' `
  --exclude '**/*.jpg' `
  --exclude '**/*.png' `
  --exclude '**/*.mp4' `
  --exclude '**/*.avi'
```

#### B. Local Clustering (No LLM Labels)
```powershell
& 'E:\Orca\tools\uv-bin\graphify.exe' cluster-only 'E:\Orca\DATN_GRAPHIFY_CACHE' `
  --graph 'E:\Orca\DATN_GRAPHIFY_CACHE\graphify-out\graph.json' `
  --no-label
```

#### C. HTML Visualization Export
```powershell
& 'E:\Orca\tools\uv-bin\graphify.exe' export html `
  --graph 'E:\Orca\DATN_GRAPHIFY_CACHE\graphify-out\graph.json'
```

#### D. Local Graph Queries & Symbol Explanations
```powershell
# Breadth-first search query across graph nodes with budget limit
& 'E:\Orca\tools\uv-bin\graphify.exe' query "CameraSlotModel" `
  --graph 'E:\Orca\DATN_GRAPHIFY_CACHE\graphify-out\graph.json' `
  --budget 2000

# Explain symbol connections and incoming/outgoing edges
& 'E:\Orca\tools\uv-bin\graphify.exe' explain "CameraSlotModel" `
  --graph 'E:\Orca\DATN_GRAPHIFY_CACHE\graphify-out\graph.json' `
  --all
```

---

## 7. Graph Statistics & Language Coverage

- **Total Nodes**: 2,197 nodes
- **Total Links**: 5,756 links (5,723 unique directed/undirected edges)
- **Detected Communities**: 172 communities
- **Language Indexing**:
  - Indexed: C# (`.cs`, `.csproj`, `.sln`) and XAML (`.xaml`) across `App/Vision`, `App/Tests`, `Dependencies/BaslerCamera`, `Dependencies/Devices`.
  - Excluded: Documentation (`Docs/**` excluded to prevent duplicate markdown/report indexing).
  - Unsupported: Structured Text (`.TcPOU`, `.TcDUT`, `.TcGVL`, `.st`) is not natively supported by Graphify tree-sitter AST extractors and was excluded (`PLC/**`).
  - Test Runner Limitation: `App/Tests/Program.cs` is indexed as a C# file but contains a custom executable regression runner; Graphify's AST graph does not prove that every Check/assertion executes or preserve runtime test semantics (no-symbol/semantic execution proof), so use the test runner for behavior.
- **Token Expenditure**: 0 input tokens, 0 output tokens (purely deterministic local AST).

---

## 8. Operational Warnings, Network Caveats & Safety Disclaimers

1. **DO NOT INVOKE VENDOR CLI DEFAULTS**:
   - Never run raw `/graphify .` or bare `graphify extract .` without the explicit `--out` and `--exclude` flags. Without explicit excludes, behavior depends on .gitignore and local files; could index unintended unignored paths/docs/backup; use command below and keep no bare `/graphify`. By default, Graphify also writes to an in-repo `graphify-out/` folder.
   - Never run `graphify install --platform codex` or similar vendor platform commands. Vendor install routines attempt to rewrite `AGENTS.md` and global agent configurations.
   - The raw vendor skill (`.agents/skills/graphify/SKILL.md`) documents generic cloud-assisted workflows and in-repo paths; use the exact PowerShell commands documented in Section 6.4 for safe, scoped execution.

2. **EXTERNAL UNPKG CDN IN `graph.html`**:
   - The exported `graph.html` file includes an external CDN dependency:
     ```html
     <script src="https://unpkg.com/vis-network@9.1.6/standalone/umd/vis-network.min.js"
             integrity="sha384-Ux6phic9PEHJ38YtrijhkzyJ8yQlH8i/+buBR8s3mAZOJrP1gwyvAcIYl3GWtpX1"
             crossorigin="anonymous"></script>
     ```
   - Opening `graph.html` in a web browser will attempt an outbound HTTP connection to `unpkg.com`. Avoid opening this file in offline or sensitive production network environments.
   - In contrast, CLI queries (`query`, `explain`, `path`) operate 100% locally and offline against `graph.json` with zero network calls.

3. **NO HARDWARE VERIFICATION CLAIM**:
   - This graph integration represents static architectural AST indexing of WPF and C# source components only.
   - It DOES NOT constitute verification, validation, or commissioning of physical hardware: SCARA robots, Gantry robot axes, Inovance MD200 inverters, ST-5114 encoder feedback, or live Hikrobot/Basler cameras.

4. **ZERO-MUTATION GUARANTEE**:
   - No edits to existing `App/Vision`, `App/Tests`, `PLC/TwinCAT`, `PLC/Mitsubishi`, `AGENTS.md`, `.gitignore`, or active releases in `ReleaseCandidate/`.
   - `.agents/skills/graphify` was newly created intentionally without modifying existing project files.
   - All 14 pre-existing unstaged modifications and pre-existing 25 baseline untracked files remain strictly preserved.

5. **TEST RUNNER & BEHAVIORAL EXECUTION LIMITATION**:
   - `App/Tests/Program.cs` is indexed as a C# file but contains a custom executable regression runner.
   - Graphify's AST graph provides no-symbol/semantic execution proof and does not prove that every Check/assertion executes or preserve runtime test semantics; use the test runner for behavior.
