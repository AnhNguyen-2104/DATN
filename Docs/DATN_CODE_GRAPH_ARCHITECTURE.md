# DATN Codebase Knowledge Graph Architecture Guide

**Document Date:** 2026-11-05  
**Codebase:** DATN Windows Industrial Line Vision & Control (WPF / .NET 8 / OpenCV)  
**Graph Engine:** Graphify v0.9.102 (Local Deterministic Tree-Sitter AST, 0 LLM Tokens)  
**Graph Artifacts:** `E:/Orca/DATN_GRAPHIFY_CACHE/graphify-out/`  
**Root Explorer CLI:** `GRAPHIFY.cmd`  

---

## 1. Overview & Knowledge Graph Statistics

The DATN codebase has been indexed into a queryable, persistent AST knowledge graph without network egress or LLM token expenditure. The graph maps C# class hierarchies, methods, callers, parameter types, fields, XAML view elements, and cross-project references across `App/` and `Dependencies/`.

| Metric | Measured Value | Scope / Notes |
|---|---|---|
| **Total Graph Nodes** | `2,197` | C# classes, methods, fields, enums, XAML elements, namespaces |
| **Total Graph Links** | `5,756` | Extracted calls, contains, references, implements, imports |
| **Unique Graph Edges** | `5,723` | Direct structural relationships |
| **Detected Communities** | `172` | Subsystems clustered via Leiden community algorithm |
| **Indexed C# Files** | `35` | `App/Vision`, `App/Tests`, `Dependencies/Devices`, `Dependencies/BaslerCamera` |
| **Indexed XAML Views** | `2` | `App.xaml`, `MainWindow.xaml` |
| **Excluded Directories** | `19 filters` | `Docs/**`, `PLC/**`, `Release/**`, `Runtime/**`, `bin/**`, `obj/**`, backups, media |
| **LLM Token Cost** | `0 tokens` | 100% deterministic local tree-sitter extraction (`GRAPHIFY_BACKEND=none`) |

---

## 2. Core Subsystems & Key Architectural Nodes

### 2.1 Vision & Tracking Pipeline (Community 4, 11, 21)
The production vision engine ingests frames, identifies rectangular plates, tracks motion along the conveyor, and calculates spatial belt coordinates:
- `PlateDetector` (`App/Vision/Vision/PlateDetector.cs`):
  - `AnalyzeAll(Mat image, VisionOptions options)`: OpenCV contour detection, candidate filtering, and hole pitch verification.
  - `DrawAll(...)`: Annotates detected plates, vertices, orientation lines, and tracking IDs.
- `MidlineTracker` (`App/Vision/Vision/MidlineTracker.cs`):
  - Tracks individual plate centroids across video frames; issues unique trigger events upon conveyor midline crossing.
- `BeltCoordinates` (`App/Vision/Vision/BeltCoordinates.cs`):
  - Maps pixel coordinates `(px, py)` into conveyor millimetric coordinates `(X_mm, Y_mm, Theta_deg)`.
- `Camera2Pipeline` (`App/Vision/Vision/Camera2Pipeline.cs`):
  - Station 02 (CAM2) isolated offline pipeline. Enforces `CAM2/...` tracker keys, fail-closed calibration validation (`IsCalibrationValid`), and transactional configuration application (`TryApplyOfflineConfig`).
- `OfflineTrayAllocator` (`App/Vision/Vision/OfflineTrayAllocator.cs`):
  - Pure in-memory tray grid allocator with strict boundary checks, sequential slot allocation, and capacity latching.

### 2.2 Camera Drivers & Device Abstraction (Community 4, 11, 26)
Abstracts dual-station GigE and USB industrial cameras:
- `UnifiedCameraService` (`Dependencies/Devices/UnifiedCameraService.cs`):
  - Unified wrapper providing a single interface for both Hikrobot GigE and Basler cameras.
- `HikDirectIpCamera` (`App/Vision/Vision/HikDirectIpCamera.cs`) & `HikCameraService` (`Dependencies/Devices/HikCameraService.cs`):
  - Direct IP socket connection and GVCP discovery for Hikrobot GigE cameras without requiring MVS studio.
- `BaslerCameraService` (`Dependencies/BaslerCamera/BaslerCameraService.cs`):
  - Pylon SDK camera wrapper for Basler USB/GigE cameras.
- `StationCameraController` (`App/Vision/Vision/StationCameraController.cs`):
  - Manages dual camera slot ownership (`CameraSlotModel`), connect/disconnect lifecycles, and frame acquisition loops.

### 2.3 PLC Communication & Interlocks (Community 11, 14, 21)
Guards all TwinCAT ADS and Mitsubishi PLC-Q communication:
- `LineInterlock` (`App/Vision/Vision/LineInterlock.cs`):
  - Evaluates ADS freshness, auxiliary E-stop feedback (ST-1228 DI0), PLC-Q link, gantry status, speed validity, and SCARA exclusion before allowing line operations.
- `LineMailboxProtocol` (`App/Vision/Vision/LineMailboxProtocol.cs`):
  - Formats, packs, and validates guarded mailbox requests for conveyor control and gantry motion.
- `AdsFifoBenchBridge` (`App/Vision/TwinCAT/AdsFifoBenchBridge.cs`):
  - Manages the 8-slot FIFO telemetry queue over TwinCAT ADS Port 851.

### 2.4 WPF Presentation & Dispatcher (Community 4, 11, 35)
WPF desktop user interface split into partial classes by responsibility:
- `MainWindow.xaml` / `MainWindow.xaml.cs`:
  - 75 ms UI dispatcher ingestion loop, camera display bindings, detection overlay rendering, and tab routing.
- `Dashboard.cs`: Line overview, system diagnostics, and conveyor calibration controls.
- `StationDashboards.cs`: Station 01 (Gantry) and Station 02 (SCARA) telemetry dashboards and safety alarm strips.
- `StationOverview.cs`: High-level multi-station status overview.

---

## 3. Quick Reference: Using `GRAPHIFY.cmd`

The repository root includes `GRAPHIFY.cmd` for instant CLI querying against the pre-built knowledge graph.

### 3.1 Explain a Symbol (`GRAPHIFY.cmd explain`)
Inspect all callers, callees, and incoming/outgoing references of any class or method:
```cmd
GRAPHIFY.cmd explain Camera2Pipeline
GRAPHIFY.cmd explain PlateDetector
GRAPHIFY.cmd explain UnifiedCameraService
GRAPHIFY.cmd explain LineInterlock
```

### 3.2 Query Concepts & Dependencies (`GRAPHIFY.cmd query`)
Search for related components, algorithms, or subsystems using natural language keywords:
```cmd
GRAPHIFY.cmd query "tray allocator"
GRAPHIFY.cmd query "conveyor calibration"
GRAPHIFY.cmd query "PlateDetector midline"
GRAPHIFY.cmd query "CameraSlotModel"
```

### 3.3 Find Dependency Paths (`GRAPHIFY.cmd path`)
Find the shortest structural dependency chain between two components:
```cmd
GRAPHIFY.cmd path "MainWindow" "UnifiedCameraService"
GRAPHIFY.cmd path "MainWindow" "OfflineTrayAllocator"
GRAPHIFY.cmd path "Camera2Pipeline" "PlateDetector"
```

### 3.4 Re-extract & Update the Graph (`GRAPHIFY.cmd extract`)
When C# or XAML code changes, update the graph using the strictly safe scoped command:
```cmd
GRAPHIFY.cmd extract
```
*Note: This command runs locally with zero LLM tokens and enforces all 19 exclusion filters, writing exclusively to `E:/Orca/DATN_GRAPHIFY_CACHE/`.*

### 3.5 Export HTML Visualization (`GRAPHIFY.cmd html`)
Exports the interactive visual network graph to `E:/Orca/DATN_GRAPHIFY_CACHE/graphify-out/graph.html`.
*(Warning: `graph.html` references the `unpkg.com` vis-network CDN when opened in a browser; do not open in sensitive offline environments).*

---

## 4. Boundaries & Safety Invariants

1. **Pure Static Analysis**: Graphify operates purely on local files using tree-sitter AST parsers. It does NOT execute code, instantiate WPF runtimes, or bind camera sockets.
2. **Zero Hardware Interaction**: The knowledge graph tool does NOT connect to TwinCAT ADS, does NOT issue MC protocol frames, does NOT actuate inverters, and does NOT trigger robot motion.
3. **TwinCAT & PLC Boundary**: TwinCAT 3 Structured Text (`.TcPOU`, `.TcDUT`, `.TcGVL`) and Mitsubishi GX Works logic are source integration boundaries and are not indexed into the C# AST graph.
4. **Test Runner Limitation**: `App/Tests/Program.cs` is indexed as C# source, but Graphify does not evaluate runtime test assertions (`Check`). Use `dotnet run --project App/Tests/Tests.csproj -c Debug --no-build` for executable verification.
5. **No Repository Pollution**: All graph data, analysis caches, and export files reside in `E:/Orca/DATN_GRAPHIFY_CACHE/`, keeping git working tree clean and preserving the ~398 GB free space on Drive E:.
