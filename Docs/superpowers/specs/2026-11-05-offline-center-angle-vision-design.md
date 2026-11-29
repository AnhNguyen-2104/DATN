# Design Specification: Isolated Offline Workpiece Center & Tilt Angle Vision Evaluation

**Document ID**: `SPEC-20261105-OFFLINE-CENTER-ANGLE-VISION`  
**Date**: 2026-11-05 (Architecture-Hardened)  
**Status**: APPROVED SPECIFICATION FOR EXECUTION  
**Target Path**: `Docs/superpowers/specs/2026-11-05-offline-center-angle-vision-design.md`  
**Companion Plan**: `Docs/superpowers/plans/2026-11-05-offline-center-angle-vision.md`  
**System Boundary**: Isolated Offline WPF Tooling (`App/Vision`), Standalone Test Runner (`App/Tests`), and Local Video / Synthetic Fixtures.  
**Safety Classification**: ZERO hardware writes, ZERO ADS motion commands, ZERO PLC online activation/download. Read-only offline exploratory evaluation only.

---

## 1. Executive Summary & Problem Scope

The objective of this design is to establish an isolated **offline OpenCV workpiece center and tilt angle evaluation tool** in DATN. It enables engineers to evaluate workpiece segmentation, pixel centroid $(C_x, C_y)$, and modulo-$90^\circ$ tilt angle $(\theta)$ on local video files or deterministic synthetic image fixtures, with optional millimeter conversion only when explicit calibration parameters are supplied.

### Critical Invariants & Architectural Boundaries
1. **Preserve Production Pipeline 100% Byte-Unchanged**:
   - `PlateDetector.cs`, `BeltCoordinates.cs`, and `BeltCoordinates.CreateTrackedPose` remain **completely byte-unchanged**.
   - All production consumers (`RecordTrigger`, `Camera2Pipeline`, `AdsFifoBenchBridge`, `CameraPipelineSimulator`, `OfflineTrayAllocator`, and TwinCAT PLC POUs) remain untouched.
   - **Zero geometric vertices** will be synthesized into any `TrackedWorkpiecePose`, FIFO queue, ADS/MC communication payload, mailbox packet, or Mitsubishi QD75 register sequence.
2. **Offline Adapter Pattern (Zero Duplicated Segmentation)**:
   - `OfflineCenterAngleDetector` acts as an **offline-only adapter** over existing `PlateDetector.AnalyzeAll`.
   - It invokes `PlateDetector.AnalyzeAll(image, options)` and maps candidates into a distinct, pixel-first `OfflineCenterAngleResult`.
   - It strictly filters out and drops all synthetic `GluePx`, `GlueMm`, and vertex representations. No synthetic points are ever exposed to the offline caller, UI, or test suite.
3. **Dedicated Background Video Loop (Non-Blocking UI, Zero Shared State)**:
   - The existing `_video` capture loop in `MainWindow.xaml.cs` (feeding `ProcessFrame`, `MidlineTracker`, and `RecordTrigger`) remains untouched and unshared.
   - Offline video playback operates on a dedicated background worker via `Task.Run` with a `CancellationTokenSource`.
   - The worker exclusively owns, opens, reads, and disposes its dedicated `VideoCapture` instance. No overlapping playback tasks can run.
   - The UI Dispatcher only receives rendered display frames and numeric benchmark metrics (latency, detected count, frame index).
   - The offline pipeline never touches `_video`, `ProcessFrame`, `RecordTrigger`, `_pendingBench`, ADS, camera SDKs, network interfaces, or PLC symbols.
4. **Pixel-First Contract**:
   - Primary outputs are pixel coordinates: $C_{x,px}, C_{y,px}$, and tilt angle $\theta \in [-45.0^\circ, +45.0^\circ)$.
   - Optional millimeter conversion is computed only when explicit positive scale ($s_{mm/px}$) and origin $(O_x, O_y)$ are supplied; otherwise, coordinates are reported and displayed in pixels (`px`).
5. **Physical Reality & Unknown Conditions**:
   - Actual physical site conditions (lens distortion, lighting gradients, glare hotspots, belt vibration, strobe sync, optical resolution, and encoder pulse scale) are **explicitly UNKNOWN** until on-site physical commissioning.
   - Detections on synthetic images and local video evaluate exploratory algorithm stability and tracking repeatability only; **no claims of certified real-world accuracy or safety readiness** are made.

---

## 2. Architecture & Data Flow Isolation

```
===================================================================================
PATHWAY 1: DEDICATED OFFLINE EVALUATION ADAPTER (NEW / COMPLETELY ISOLATED)
===================================================================================
Local Video File (.avi / .mp4 via dedicated OpenFileDialog) OR Synthetic Mat Fixtures
                                       │
                                       ▼
                     Task.Run (Isolated Worker Thread)
                - Dedicated VideoCapture instance owned by worker
                - Controlled via CancellationTokenSource
                - Zero UI Dispatcher blocking
                                       │
                                       ▼
        OfflineCenterAngleDetector (Adapter over PlateDetector.AnalyzeAll)
     - Calls PlateDetector.AnalyzeAll(image, options) [BYTE-UNCHANGED]
     - Strips synthetic GluePx and GlueMm completely
     - Extracts Centroid (px) and Modulo-90 Angle in [-45, +45) deg
                                       │
                                       ▼
                         OfflineCenterAngleResult
             - Found: bool
             - CenterPxX, CenterPxY: double (Primary)
             - AngleDeg: double (Normalized to [-45.0, +45.0))
             - CenterX_mm, CenterY_mm, ThetaDeg: double? (Optional, null if no calib)
             - Confidence: double
             - OutlinePx: Point2f[] (Bounding box corners)
             - Status: string
             - ZERO Vertices, ZERO Glue Points, ZERO Production Pose Types
                                       │
                                       ▼
        Marshaled to UI: Dedicated Offline Evaluation Section (MainWindow)
             - Explicit Banner: [OFFLINE EVALUATION ONLY - NO PLC / FIFO]
             - Displays: Centroid Px (or mm if calib supplied), Angle θ, Latency (ms)
             - Dedicated Offline Preview Image
                                       │
                                       X
             [ARCHITECTURAL HARD BARRIER: CANNOT REACH ADS / FIFO / PLC]


===================================================================================
PATHWAY 2: LEGACY DEMO VIDEO PLAYBACK (EXISTING - 100% UNCHANGED)
===================================================================================
_video -> OnTick -> ProcessFrame -> MidlineTracker -> RecordTrigger -> _pendingBench


===================================================================================
PATHWAY 3: PRODUCTION RUNTIME & ADS GATEWAY (EXISTING - 100% UNCHANGED)
===================================================================================
Live Cameras -> PlateDetector -> BeltCoordinates.CreateTrackedPose -> AdsFifoBenchBridge
                     (Guarded by MAIN.bLegacyMotionPublisherAllow = FALSE)
```

---

## 3. Dedicated Offline Evaluation Type & API Contract

### 3.1. OfflineCenterAngleResult Record
Located in new file `App/Vision/Vision/OfflineCenterAngleDetector.cs`:
```csharp
namespace PlateVision50.Vision;

public sealed record OfflineCenterAngleResult(
    bool Found,
    double CenterPxX,
    double CenterPxY,
    double AngleDeg,          // Normalized modulo 90 into [-45.0, +45.0) in image space
    double? CenterX_mm,       // Nullable: populated only when explicit calibration provided
    double? CenterY_mm,       // Nullable: populated only when explicit calibration provided
    double? ThetaDeg,         // Nullable: conveyor frame angle if calibration & direction provided
    double? MmPerPixel,       // Nullable: explicit scale if supplied
    double Confidence,        // Quality metric based on contour aspect ratio and fill factor
    Point2f[] OutlinePx,      // 4 corners of the RotatedRect in pixel space
    string Status)
{
    public static OfflineCenterAngleResult None(string status) =>
        new(false, 0.0, 0.0, 0.0, null, null, null, null, 0.0, Array.Empty<Point2f>(), status);
}
```

### 3.2. OfflineCenterAngleDetector Adapter API
```csharp
public static class OfflineCenterAngleDetector
{
    // Adapts existing PlateDetector.AnalyzeAll without duplicating contour/geometry logic
    public static OfflineCenterAngleResult Detect(
        Mat image,
        double? fixedMmPerPixel = null,
        double? originPxX = null,
        double? originPxY = null,
        BeltDirection? direction = null,
        VisionOptions? options = null);

    public static IReadOnlyList<OfflineCenterAngleResult> DetectAll(
        Mat image,
        double? fixedMmPerPixel = null,
        double? originPxX = null,
        double? originPxY = null,
        BeltDirection? direction = null,
        VisionOptions? options = null);

    public static Mat DrawOverlay(
        Mat image,
        IReadOnlyList<OfflineCenterAngleResult> results);
}
```

### 3.3. Adapter Transformation Pipeline
1. `DetectAll` constructs a temporary `VisionOptions` with default or provided parameters.
2. Calls production `PlateDetector.AnalyzeAll(image, opt)`.
3. For each returned `PlateResult`:
   - Extracts `CenterPxX`, `CenterPxY`, and `OutlinePx`.
   - Normalizes orientation:
     ```csharp
     double angle = p.AngleDeg;
     while (angle >= 45.0) angle -= 90.0;
     while (angle < -45.0) angle += 90.0;
     ```
   - If `fixedMmPerPixel > 0` and origin is finite:
     Populates `CenterX_mm`, `CenterY_mm`, `ThetaDeg`, and `MmPerPixel` using `BeltCoordinates.Map`.
   - If calibration parameters are omitted:
     Sets `CenterX_mm = null`, `CenterY_mm = null`, `ThetaDeg = null`, `MmPerPixel = null`.
   - **Completely discards** `p.GluePx` and `p.GlueMm`.
4. Returns pure `OfflineCenterAngleResult` instances.

---

## 4. Asynchronous Non-Blocking Video Playback Lifecycle & Native Limitations

In `App/Vision/MainWindow.OfflineEval.cs` (partial class):
1. **Thread Ownership**:
   - `VideoCapture` is allocated, read, and disposed strictly inside a background `Task.Run` worker loop (`using var vid = new VideoCapture(filePath);`).
   - The UI Dispatcher never touches the native `VideoCapture` handle, preventing cross-thread native memory corruption.
2. **Finite File Playback (No Endless Looping)**:
   - The worker processes the video file linearly to natural EOF (`!vid.Read(frame) || frame.Empty() => break;`).
   - Finite processing guarantees that an uncancelled loop terminates naturally upon reaching the end of the file.
3. **Native Read Un-cancellability & Bounded Detach**:
   - *Hardware/P/Invoke Reality*: Native OpenCV `VideoCapture.Read` wraps underlying C++ DirectShow/MediaFoundation I/O. It cannot be interrupted by managed `CancellationToken`.
   - *Bounded Stop*: `StopOfflineEvalLoopAsync(timeoutMs: 500)` cancels the token and awaits worker completion using `Task.WhenAny(_offlineEvalTask, Task.Delay(timeoutMs))`.
   - If native `Read` blocks beyond timeout on corrupt/slow media, the UI thread **detaches safely** rather than deadlocking the Dispatcher or attempting unsafe cross-thread disposal of `VideoCapture`.
4. **Worker Overlap Prevention**:
   - `_offlineEvalTask` reference is preserved across timeouts.
   - `StartOfflineEvalLoopAsync` explicitly checks `if (_offlineEvalTask != null && !_offlineEvalTask.IsCompleted)` and refuses to launch a second worker, reporting: `"Previous evaluation worker still stopping; please wait."`
   - This guarantees that two concurrent workers can never run or access `VideoCapture` simultaneously.
5. **Stale Callback Invalidation via Generation Token**:
   - An integer token `_offlineEvalGeneration` is incremented whenever a session starts or stops.
   - Dispatched UI callbacks check `if (generation != _offlineEvalGeneration || _isWindowClosed) return;`. Stale frames from previous runs are dropped immediately without mutating the UI.
6. **Window Closed Teardown**:
   - When `MainWindow.Closed` fires, `_isWindowClosed = true` and `StopOfflineEvalLoopAsync(timeoutMs: 300)` is invoked to trigger cooperative worker exit.
7. **Task.Run Scheduling Token Omission**:
   - `Task.Run` is invoked without a scheduling token parameter (`Task.Run(workerAction)`).
   - This guarantees the worker delegate always enters, checks `token.IsCancellationRequested` at entry, and executes its `finally` block to clear `_isRunning = false` and clean up resources, even if cancellation occurred prior to thread dispatch.
---

## 5. Architectural Acceptance Tests

Verified in `App/Tests/Program.cs`:
1. **Type Boundary Isolation**:
   - Reflection test proves that `OfflineCenterAngleDetector` and `OfflineCenterAngleResult` do not reference or expose `PlateResult`, `TrackedWorkpiecePose`, or `ConveyorVertex`.
   - Reflection test proves that `BeltCoordinates.CreateTrackedPose` requires `PlateResult` and has no overload for `OfflineCenterAngleResult`.
2. **Dependency Boundary Isolation**:
   - Reflection test proves that `OfflineCenterAngleDetector` has zero references to `Beckhoff.TwinCAT`, `TwinCAT.Ads`, `PlateVision50.TwinCAT`, or `PlateVision50.Trigger`.
3. **Pixel-First & Nullable Millimeter Contract**:
   - Unit test verifies that when calibration is omitted, `CenterX_mm == null`, `CenterY_mm == null`, and pixel coordinates are finite.
   - Unit test verifies that when calibration is provided, millimeter fields are accurately mapped.
4. **Deterministic Synthetic Accuracy Suite**:
   - Synthetic frames with known orientations ($0^\circ, 15^\circ, -30^\circ, 35.5^\circ, 44^\circ$) resolve with pixel centroid error $< 1.5\text{ px}$ and angular error $< 1.5^\circ$.
5. **Deterministic Session Behavioral Lifecycle Tests (OfflineVideoEvaluationSession)**:
   - Finite EOF completion: `SyntheticFrameSequence` verifies $N$ frames process and terminate at natural EOF with source cleanly disposed.
   - Concurrent overlap refusal: `BlockingFrameSource` verifies a second `StartAsync` call is strictly refused with status `"Previous evaluation worker still stopping; please wait."` while the active worker runs.
   - Stale-generation result suppression: verifies advancing generation token suppresses callbacks from prior cancelled sessions.
   - Responsive mid-stream cancellation: verifies stopping a session terminates processing cleanly between frames.
   - Pre-start cancellation: Test H uses an injectable worker scheduling seam to prove that cancellation before delegate entry clears `IsRunning`, never allocates source, and does not falsely refuse subsequent start.
6. **Observational Local Video Test (Non-Tautological)**:
   - Observational video test: if local video file is present, verifies that at least one frame is read (`readFrames > 0`), reporting detection rate without false accuracy claims. Skips safely if absent.
---

## 6. Pre-Edit Backup Protocol

Before any source files are modified during plan execution:
1. Target files to be edited are strictly limited to:
   - `App/Tests/Tests.csproj` (modify to link new adapter file)
   - `App/Tests/Program.cs` (modify to add tests)
   - `App/Vision/MainWindow.xaml` (modify to add isolated offline evaluation UI card)
   - `App/Vision/MainWindow.OfflineEval.cs` (new partial class file)
   *(Note: `App/Vision/Vision/OfflineCenterAngleDetector.cs` is a new file and does not pre-exist).*
2. A restorable copy of the **current on-disk working files** for these paths will be stored under:
   `Docs/BACKUP_20261105_OFFLINE_CENTER_ANGLE/`
3. Pre-existing uncommitted changes across other repository files are preserved as-is. **No git reset, no git cherry-pick, and no git commit operations** will be performed during backup creation.

---

## 7. Non-Operational Commissioning Handoff (Marked NOT VERIFIED)

> **STATUS: NOT VERIFIED / PENDING SITE COMMISSIONING**  
> **CLASSIFICATION: INFORMATIONAL HANDOFF ONLY — DO NOT OPERATE**  
> This software document does NOT direct, authorize, or permit any physical motion, manual jogging, relay trip testing, VFD start/stop, conveyor displacement, camera rewiring, network reconfiguration, or live PLC commands.
> All physical equipment states, optical alignments, and site wiring are **strictly UNKNOWN** from software context.
> Any on-site physical commissioning procedure must be separately designed, planned, and authorized by the certified site safety engineer.

- **Physical Safety Loop**: Actual physical existence and wiring topology remain UNKNOWN. Verify whether approved electrical/safety drawings specify independent hardwired safety loops through separately authorized site review. Crevis ST-1228 DI0 is auxiliary software telemetry only, not a certified safety boundary.
- **Station 01 Optical Interface (Basler USB)**: Physical focus, aperture, mounting deflection, and strobe pulse wiring are UNKNOWN. Software evaluation is strictly restricted to offline synthetic fixtures and local video files.
- **Station 02 SCARA & Camera Interface (Hikrobot GigE)**: Physical cabling and switch bindings are UNKNOWN. Station 02 SCARA is uncommissioned and reserved; no motion commands may be sent. Network settings must remain untouched.
- **Encoder Scaling ($K_{enc}$)**: Crevis ST-5114 pulse ratio is UNKNOWN. Software operates in pixel space ($px$) with null millimeter outputs. No conveyor motion or jogging is directed.
- **Optical Homography**: Real-world optical distortion and planar scaling are UNKNOWN; baseline demo video physical origin is unverified.
- **TwinCAT Compile Gates**: `MAIN.bLegacyMotionPublisherAllow = FALSE` and `bAutoDispatchEnable = FALSE` remain compile-time gates in source.
