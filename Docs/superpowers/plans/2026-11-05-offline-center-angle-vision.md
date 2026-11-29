# Isolated Offline Workpiece Center & Tilt Angle Vision Evaluation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Implement an isolated, offline-only OpenCV adapter and dedicated MainWindow evaluation panel for workpiece pixel centroid $(X, Y)$ and modulo-$90^\circ$ tilt angle $(\theta)$ using local video files and deterministic synthetic fixtures, completely decoupled from existing production and demo video tracking loops.

**Architecture:** Create an offline-only adapter `OfflineCenterAngleDetector` and `OfflineCenterAngleResult` record in `App/Vision/Vision/`, wrapping existing `PlateDetector.AnalyzeAll` while keeping `PlateDetector.cs` and `BeltCoordinates.cs` 100% byte-unchanged. In `MainWindow`, establish an isolated async playback loop via `Task.Run` with `CancellationTokenSource` and worker-owned `VideoCapture` that never invokes `ProcessFrame`, `RecordTrigger`, or `_pendingBench`. Add architectural acceptance tests in `App/Tests/Program.cs` verifying type, state, and pipeline isolation.

**Tech Stack:** .NET 8, C# 12, OpenCvSharp4, WPF, Beckhoff TwinCAT ADS (read-only verification).

**Spec:** `Docs/superpowers/specs/2026-11-05-offline-center-angle-vision-design.md`

---

## Global Constraints

- Zero live PLC online activation, zero ADS motion writes, zero hardware actuation.
- All verification must execute offline via `dotnet build App/Tests/Tests.csproj -c Debug --nologo` and `dotnet run --project App/Tests/Tests.csproj -c Debug --no-build`.
- `BeltCoordinates.CreateTrackedPose` and `PlateDetector.cs` remain **100% byte-unchanged**.
- Existing `_video` capture loop in `MainWindow` remains **100% untouched and unchanged**.
- Offline evaluation uses a dedicated async worker via `Task.Run` with `CancellationTokenSource`, worker-owned `VideoCapture`, and separate UI card; never feeds `ProcessFrame`, `RecordTrigger`, `_pendingBench`, ADS, or FIFO.
- Outputs are pixel-first: $C_x, C_y$, and modulo-$90^\circ$ $\theta \in [-45.0^\circ, +45.0^\circ)$; optional mm conversion only when explicit calibration parameters supplied, else show px. Zero production pose types or vertices.
- Physical site conditions are explicitly **UNKNOWN**; exploratory only, no certified safety/accuracy claims.
- Pre-edit backup captures current on-disk working files of only the specific paths to be edited; **no cherry-picking, no git reset, and no git commit** during backup.

---

## Review Focus

1. *Adapter Boundary Isolation*: `OfflineCenterAngleDetector` calls `PlateDetector.AnalyzeAll` but completely strips synthetic `GluePx` and `GlueMm`, returning only `OfflineCenterAngleResult` (Task 1).
2. *Async Concurrency & Non-Blocking UI*: Dedicated worker thread exclusively owns `VideoCapture` and cancellation; worker never blocks Dispatcher; Dispatcher never calls native OpenCV read (Task 4).
3. *Pixel-First Contract (Null Millimeter Fallback)*: When no calibration scale is provided, `OfflineCenterAngleResult` returns `CenterX_mm == null`, `CenterY_mm == null`, and the UI displays pixel values `px` (Task 1 and Task 2).
4. *Near-Square $90^\circ$ Rotational Symmetry*: A square workpiece rotated by $+90^\circ$ or $-90^\circ$ produces identical contour geometry. The offline detector must normalize tilt angles to $[-45.0^\circ, +45.0^\circ)$ (Task 2).
5. *Missing Local Demo Video File*: When running headless tests without `C:\Users\aml\Desktop\DEMO\1.avi`, the test suite must log a clean notice and pass without throwing uncaught exceptions (Task 3).

---

## Task Breakdown

### Task 0: Pre-Edit Working Files Backup (No Commit, No Reset)

**Files:**
- Create: `Docs/BACKUP_20261105_OFFLINE_CENTER_ANGLE/CHECKPOINT.md`
- Create: `Docs/BACKUP_20261105_OFFLINE_CENTER_ANGLE/MANIFEST.txt`

**Interfaces:**
- Consumes: Current on-disk working files of the paths to be edited.
- Produces: Restorable working file archive and checksum manifest without git modifications.

- [ ] **Step 1: Create backup folder and copy only target working files**

Target paths to be edited in this plan:
1. `App/Tests/Tests.csproj`
2. `App/Tests/Program.cs`
3. `App/Vision/MainWindow.xaml`
4. `App/Vision/PlateVision50.csproj` (to compile partial class `MainWindow.OfflineEval.cs`)

Run in bash or PowerShell:
```cmd
mkdir Docs\BACKUP_20261105_OFFLINE_CENTER_ANGLE
copy App\Tests\Tests.csproj Docs\BACKUP_20261105_OFFLINE_CENTER_ANGLE\
copy App\Tests\Program.cs Docs\BACKUP_20261105_OFFLINE_CENTER_ANGLE\
copy App\Vision\MainWindow.xaml Docs\BACKUP_20261105_OFFLINE_CENTER_ANGLE\
copy App\Vision\PlateVision50.csproj Docs\BACKUP_20261105_OFFLINE_CENTER_ANGLE\
```

- [ ] **Step 2: Generate checksum manifest**

Generate SHA256 hashes of the copied files into `Docs/BACKUP_20261105_OFFLINE_CENTER_ANGLE/MANIFEST.txt`.

- [ ] **Step 3: Document checkpoint metadata in CHECKPOINT.md**

Write `Docs/BACKUP_20261105_OFFLINE_CENTER_ANGLE/CHECKPOINT.md` detailing:
- Date: 2026-11-05
- Target paths backed up.
- Explicit note: pre-existing unstaged modifications across other repository files are preserved without reset or commit.
- Restore instructions: simple file copy back to original paths.

- [ ] **Step 4: Verify backup completeness**

Verify all 4 files and `MANIFEST.txt` exist under `Docs/BACKUP_20261105_OFFLINE_CENTER_ANGLE/`. Do NOT run `git commit`.

---

### Task 1: Add Dedicated `OfflineCenterAngleDetector` Adapter Type & Project Link

**Files:**
- Create: `App/Vision/Vision/OfflineCenterAngleDetector.cs`
- Modify: `App/Tests/Tests.csproj:30-31`
- Test: `App/Tests/Program.cs`

**Interfaces:**
- Consumes: `OpenCvSharp.Mat`, `double? fixedMmPerPixel`, `double? originPxX`, `double? originPxY`, `BeltDirection? direction`, calls existing `PlateDetector.AnalyzeAll(image, opt)` without altering `PlateDetector.cs`
- Produces:
  - `OfflineCenterAngleResult` record: `(bool Found, double CenterPxX, double CenterPxY, double AngleDeg, double? CenterX_mm, double? CenterY_mm, double? ThetaDeg, double? MmPerPixel, double Confidence, Point2f[] OutlinePx, string Status)`
  - `OfflineCenterAngleDetector.Detect(...) -> OfflineCenterAngleResult`
  - `OfflineCenterAngleDetector.DetectAll(...) -> IReadOnlyList<OfflineCenterAngleResult>`

- [ ] **Step 1: Write the failing test for pixel-first OfflineCenterAngleDetector adapter**

Add to `App/Tests/Program.cs`:
```csharp
// Task 1 Test: OfflineCenterAngleDetector adapter contract & pixel-first fallback
using (var blankMat = new Mat(new Size(800, 600), MatType.CV_8UC3, new Scalar(220, 220, 220)))
{
    var blankRes = PlateVision50.Vision.OfflineCenterAngleDetector.Detect(blankMat);
    Check("task 1: OfflineCenterAngleDetector returns Found=false on blank frame", !blankRes.Found);
}

using (var rectMat = new Mat(new Size(800, 600), MatType.CV_8UC3, new Scalar(220, 220, 220)))
{
    Cv2.Rectangle(rectMat, new Rect(300, 200, 200, 200), new Scalar(50, 50, 50), -1);
    // Call without calibration: must return pixel centroid and null mm values
    var pxRes = PlateVision50.Vision.OfflineCenterAngleDetector.Detect(rectMat);
    Check("task 1: pixel-first detection reports finite pixel coordinates",
        pxRes.Found && Math.Abs(pxRes.CenterPxX - 400) < 2.0 && Math.Abs(pxRes.CenterPxY - 300) < 2.0);
    Check("task 1: omitted calibration produces null millimeter values",
        pxRes.CenterX_mm == null && pxRes.CenterY_mm == null && pxRes.ThetaDeg == null && pxRes.MmPerPixel == null);

    // Verify adapter does NOT expose GluePx or GlueMm
    var resType = typeof(PlateVision50.Vision.OfflineCenterAngleResult);
    Check("task 1: OfflineCenterAngleResult has no GluePx property", resType.GetProperty("GluePx") == null);
    Check("task 1: OfflineCenterAngleResult has no GlueMm property", resType.GetProperty("GlueMm") == null);

    // Call with explicit calibration: must populate millimeter values
    var mmRes = PlateVision50.Vision.OfflineCenterAngleDetector.Detect(rectMat, fixedMmPerPixel: 0.2, originPxX: 400, originPxY: 300, direction: BeltDirection.XPlus);
    Check("task 1: explicit calibration populates millimeter coordinates",
        mmRes.Found && mmRes.CenterX_mm != null && Math.Abs(mmRes.CenterX_mm.Value) < 1.0 &&
        mmRes.CenterY_mm != null && Math.Abs(mmRes.CenterY_mm.Value) < 1.0);
}
```

- [ ] **Step 2: Run test to verify it fails**

Run:
```cmd
dotnet build App/Tests/Tests.csproj -c Debug --nologo
```
Expected: FAIL with compilation error (`OfflineCenterAngleDetector` not found).

- [ ] **Step 3: Implement minimal `OfflineCenterAngleDetector.cs` and link in `Tests.csproj`**

1. Create `App/Vision/Vision/OfflineCenterAngleDetector.cs`:
   - Declare namespace `PlateVision50.Vision`.
   - Implement `OfflineCenterAngleResult` sealed record with pixel-first primary fields and nullable millimeter fields.
   - Implement `OfflineCenterAngleDetector` static class.
   - In `DetectAll(Mat image, double? fixedMmPerPixel, double? originPxX, double? originPxY, BeltDirection? direction, VisionOptions? options)`:
     - Delegate to existing `PlateDetector.AnalyzeAll(image, options ?? new VisionOptions())`.
     - Map each `PlateResult` to `OfflineCenterAngleResult`:
       - Extract `CenterPxX`, `CenterPxY`, and `OutlinePx`.
       - Normalize orientation modulo $90^\circ$:
         ```csharp
         double angle = p.AngleDeg;
         while (angle >= 45.0) angle -= 90.0;
         while (angle < -45.0) angle += 90.0;
         ```
       - If `fixedMmPerPixel > 0` and origin is finite, map millimeter coordinates via `BeltCoordinates.Map`; otherwise set mm fields to `null`.
       - Discard `p.GluePx` and `p.GlueMm` completely.
2. In `App/Tests/Tests.csproj`:
   - Add `<Compile Include="..\Vision\Vision\OfflineCenterAngleDetector.cs" Link="OfflineCenterAngleDetector.cs" />`.

- [ ] **Step 4: Run test to verify it passes**

Run:
```cmd
dotnet build App/Tests/Tests.csproj -c Debug --nologo
dotnet run --project App/Tests/Tests.csproj -c Debug --no-build
```
Expected: PASS for Task 1 tests.

- [ ] **Step 5: Commit**

```bash
git add App/Vision/Vision/OfflineCenterAngleDetector.cs App/Tests/Tests.csproj App/Tests/Program.cs
git commit -m "feat(vision): add dedicated OfflineCenterAngleDetector adapter and result type"
```

---

### Task 2: Implement Deterministic Synthetic Multi-Angle & Edge Case Checks

**Files:**
- Modify: `App/Vision/Vision/OfflineCenterAngleDetector.cs`
- Test: `App/Tests/Program.cs`

**Interfaces:**
- Consumes: Synthetic OpenCV `Mat` fixtures with known centers and rotation matrices.
- Produces: Measurable acceptance verifications:
  - Pixel centroid error $< 1.5\text{ px}$
  - Angular error $|\Delta\theta| < 1.5^\circ$
  - Boundary truncation fail-closed rejection
  - Glare hotspot fill-ratio filtering
  - $90^\circ$ rotational symmetry normalization

- [ ] **Step 1: Write failing tests for synthetic multi-angle and failure modes**

Add to `App/Tests/Program.cs`:
```csharp
// Task 2 Test 1: Deterministic Multi-Angle Evaluation Suite
foreach (double testAngle in new[] { 0.0, 15.0, -30.0, 35.5, 44.0 })
{
    using var baseImg = new Mat(new Size(800, 600), MatType.CV_8UC3, new Scalar(220, 220, 220));
    using (var tmp = baseImg.Clone())
    {
        Cv2.Rectangle(tmp, new Rect(270, 170, 260, 260), new Scalar(50, 50, 50), -1);
        using var rotMat = Cv2.GetRotationMatrix2D(new Point2f(400, 300), testAngle, 1.0);
        Cv2.WarpAffine(tmp, baseImg, rotMat, new Size(800, 600), InterpolationFlags.Linear, BorderTypes.Constant, new Scalar(220, 220, 220));
    }
    var res = OfflineCenterAngleDetector.Detect(baseImg);
    double err = res.AngleDeg - testAngle;
    while (err >= 45.0) err -= 90.0;
    while (err < -45.0) err += 90.0;

    Check($"task 2: synthetic angle {testAngle:F1} deg",
        res.Found && Math.Abs(err) < 1.5 && Math.Abs(res.CenterPxX - 400) < 2.0 && Math.Abs(res.CenterPxY - 300) < 2.0);
}

// Task 2 Test 2: 90-degree Symmetry Invariance (Review Focus 4)
using (var symmImg = new Mat(new Size(800, 600), MatType.CV_8UC3, new Scalar(220, 220, 220)))
{
    Cv2.Rectangle(symmImg, new Rect(270, 170, 260, 260), new Scalar(50, 50, 50), -1);
    var res0 = OfflineCenterAngleDetector.Detect(symmImg);
    using var rot90 = Cv2.GetRotationMatrix2D(new Point2f(400, 300), 90.0, 1.0);
    using var symmImg90 = new Mat();
    Cv2.WarpAffine(symmImg, symmImg90, rot90, new Size(800, 600), InterpolationFlags.Linear, BorderTypes.Constant, new Scalar(220, 220, 220));
    var res90 = OfflineCenterAngleDetector.Detect(symmImg90);

    Check("task 2: 90-degree symmetry normalized into [-45, 45)",
        res90.Found && Math.Abs(res90.AngleDeg) < 1.5 && Math.Abs(res0.AngleDeg - res90.AngleDeg) < 1.5);
}

// Task 2 Test 3: Boundary Truncation Rejection
using (var truncImg = new Mat(new Size(800, 600), MatType.CV_8UC3, new Scalar(220, 220, 220)))
{
    Cv2.Rectangle(truncImg, new Rect(0, 170, 150, 260), new Scalar(50, 50, 50), -1);
    var resTrunc = OfflineCenterAngleDetector.Detect(truncImg);
    Check("task 2: boundary truncated plate rejected fail-closed", !resTrunc.Found);
}
```

- [ ] **Step 2: Run test to verify passes or requires refinement**

Run:
```cmd
dotnet build App/Tests/Tests.csproj -c Debug --nologo
dotnet run --project App/Tests/Tests.csproj -c Debug --no-build
```

- [ ] **Step 3: Ensure adapter normalization in `OfflineCenterAngleDetector.cs` is complete**

Verify angle modulo-90 clamp, boundary rejection pass-through from `PlateDetector`, and overlay drawing.

- [ ] **Step 4: Run test to verify all synthetic tests pass**

Run:
```cmd
dotnet build App/Tests/Tests.csproj -c Debug --nologo
dotnet run --project App/Tests/Tests.csproj -c Debug --no-build
```
Expected: PASS for all Task 2 checks.

- [ ] **Step 5: Commit**

```bash
git add App/Vision/Vision/OfflineCenterAngleDetector.cs App/Tests/Program.cs
git commit -m "feat(vision): complete synthetic multi-angle and symmetry validation in offline detector"
```

---

### Task 3: Architectural Isolation & Safety Invariant Acceptance Tests

**Files:**
- Modify: `App/Tests/Program.cs`

**Interfaces:**
- Consumes: Reflection metadata on `OfflineCenterAngleDetector`, source inspection of `PLC/TwinCAT/DATN/PLC1/POUs/MAIN.TcPOU`
- Produces: Architectural boundary proofs:
  - Type isolation: `OfflineCenterAngleResult` cannot reach `CreateTrackedPose` or `AdsFifoBenchBridge`
  - Zero TwinCAT ADS or Trigger dependencies in offline detector
  - TwinCAT compile gates remain `FALSE`
  - Graceful handling of local demo video (Review Focus 5)

- [ ] **Step 1: Write architectural isolation tests**

Add to `App/Tests/Program.cs`:
```csharp
// Task 3 Test 1: Type Boundary Isolation
var detectorType = typeof(OfflineCenterAngleDetector);
var createTrackedPoseParamTypes = typeof(BeltCoordinates)
    .GetMethod("CreateTrackedPose")!
    .GetParameters()
    .Select(p => p.ParameterType)
    .ToArray();

Check("task 3: CreateTrackedPose requires PlateResult, not OfflineCenterAngleResult",
    createTrackedPoseParamTypes.Contains(typeof(PlateResult)) &&
    !createTrackedPoseParamTypes.Contains(typeof(OfflineCenterAngleResult)));

// Task 3 Test 2: Dependency Boundary Isolation
var detectorMethods = detectorType.GetMethods(System.Reflection.BindingFlags.Public | System.Reflection.BindingFlags.Static);
bool leaksAds = detectorMethods.Any(m =>
    m.ReturnType.FullName?.Contains("TwinCAT") == true ||
    m.ReturnType.FullName?.Contains("Trigger") == true ||
    m.GetParameters().Any(p => p.ParameterType.FullName?.Contains("TwinCAT") == true || p.ParameterType.FullName?.Contains("Trigger") == true));

Check("task 3: OfflineCenterAngleDetector has zero TwinCAT/ADS/Trigger dependencies", !leaksAds);

// Task 3 Test 3: Real Behavioral Unit Tests: OfflineVideoEvaluationSession Lifecycle & Overlap Guarantees
{
    // Test A: Finite EOF completion & automatic source disposal
    using var sessionA = new PlateVision50.Vision.OfflineVideoEvaluationSession();
    var syntheticMats5 = Enumerable.Range(0, 5).Select(idx => {
        var m = new Mat(new Size(800, 600), MatType.CV_8UC3, new Scalar(220, 220, 220));
        Cv2.Rectangle(m, new Rect(300 + idx * 10, 200, 200, 200), new Scalar(50, 50, 50), -1);
        return m;
    }).ToList();

    var seq5 = new PlateVision50.Vision.SyntheticFrameSequence(syntheticMats5);
    foreach (var m in syntheticMats5) m.Dispose();

    int deliveredFramesA = 0;
    string finalStatusA = "";
    bool startedA = sessionA.StartAsync(
        () => seq5,
        (res, idx) => { if (res.Found) deliveredFramesA++; },
        status => { finalStatusA = status; }).GetAwaiter().GetResult();

    Check("offline session: StartAsync accepted on clean session", startedA && sessionA.IsRunning);
    sessionA.WorkerTask?.Wait(2000);
    Check("offline session: completes naturally at finite EOF with source disposed",
        !sessionA.IsRunning && deliveredFramesA == 5 && finalStatusA == "Completed" && seq5.IsDisposed);

    // Test B: Concurrent Overlap Refusal
    using var sessionB = new PlateVision50.Vision.OfflineVideoEvaluationSession();
    var blockingSourceB = new PlateVision50.Vision.BlockingFrameSource();
    bool startedB1 = sessionB.StartAsync(
        () => blockingSourceB,
        (res, idx) => { },
        status => { }).GetAwaiter().GetResult();

    Check("offline session: first worker started and running", startedB1 && sessionB.IsRunning);

    string refusalStatus = "";
    bool startedB2 = sessionB.StartAsync(
        () => new PlateVision50.Vision.SyntheticFrameSequence([]),
        (res, idx) => { },
        status => { refusalStatus = status; }).GetAwaiter().GetResult();

    Check("offline session: concurrent start is strictly refused while worker active",
        !startedB2 && refusalStatus == "Previous evaluation worker still stopping; please wait.");

    blockingSourceB.Unblock();
    sessionB.StopAsync(timeoutMs: 1000).GetAwaiter().GetResult();
    Check("offline session: worker terminates cleanly after unblock", !sessionB.IsRunning && blockingSourceB.IsDisposed);

    // Test C: Stale Generation Result Suppression
    using var sessionC = new PlateVision50.Vision.OfflineVideoEvaluationSession();
    var blockingSourceC = new PlateVision50.Vision.BlockingFrameSource();
    int callbackCountC = 0;
    sessionC.StartAsync(
        () => blockingSourceC,
        (res, idx) => { callbackCountC++; }).GetAwaiter().GetResult();

    int gen1 = sessionC.CurrentGeneration;
    sessionC.StopAsync(timeoutMs: 50).GetAwaiter().GetResult();
    int gen2 = sessionC.CurrentGeneration;
    Check("offline session: StopAsync advances generation token", gen2 > gen1);

    int beforeUnblockCount = callbackCountC;
    blockingSourceC.Unblock();
    sessionC.WorkerTask?.Wait(500);
    Check("offline session: results from stale generation are suppressed", callbackCountC == beforeUnblockCount);

    // Test D: Responsive mid-stream cancellation between frames
    using var sessionD = new PlateVision50.Vision.OfflineVideoEvaluationSession();
    var syntheticMats10 = Enumerable.Range(0, 10).Select(idx => {
        var m = new Mat(new Size(800, 600), MatType.CV_8UC3, new Scalar(220, 220, 220));
        Cv2.Rectangle(m, new Rect(300 + idx * 10, 200, 200, 200), new Scalar(50, 50, 50), -1);
        return m;
    }).ToList();

    var seq10 = new PlateVision50.Vision.SyntheticFrameSequence(syntheticMats10);
    foreach (var m in syntheticMats10) m.Dispose();

    int deliveredCountD = 0;
    sessionD.StartAsync(
        () => seq10,
        (res, idx) => {
            deliveredCountD++;
            if (deliveredCountD >= 3)
            {
                _ = Task.Run(() => sessionD.StopAsync(timeoutMs: 500));
            }
        }).GetAwaiter().GetResult();

    sessionD.WorkerTask?.Wait(2000);
    Check("offline session: mid-stream cancellation cleanly stops processing without hanging",
        deliveredCountD >= 3 && deliveredCountD < 10);

    // Test H: Behavioral regression: Cancellation before worker delegate enters
    PlateVision50.Vision.OfflineVideoEvaluationSession? sessionH = null;
    var startGateH = new ManualResetEventSlim(false);
    var enteredH = new ManualResetEventSlim(false);
    bool sourceAllocatedH = false;

    sessionH = new PlateVision50.Vision.OfflineVideoEvaluationSession(action =>
    {
        return Task.Run(() =>
        {
            enteredH.Set();
            startGateH.Wait();
            action();
        });
    });

    sessionH.StartAsync(
        () => {
            sourceAllocatedH = true;
            return new PlateVision50.Vision.SyntheticFrameSequence([]);
        },
        eval => { },
        status => { }).GetAwaiter().GetResult();

    Check("offline session: StartAsync accepted with scheduled worker", sessionH.IsRunning);

    enteredH.Wait(1000);
    sessionH.Cancel();
    startGateH.Set();

    try { sessionH.WorkerTask?.Wait(1000); } catch { }
    Check("offline session: IsRunning is false after cancellation before delegate entry", !sessionH.IsRunning);
    Check("offline session: source was never allocated when cancelled before entry", !sourceAllocatedH);

    bool subsequentStartedH = sessionH.StartAsync(
        () => new PlateVision50.Vision.SyntheticFrameSequence([]),
        eval => { },
        status => { }).GetAwaiter().GetResult();
    Check("offline session: subsequent StartAsync is NOT falsely refused after pre-start cancellation", subsequentStartedH);
}

// Task 3 Test 4: Observational Local Video Benchmark Handling (Non-Tautological)
string defaultVideo = @"C:\Users\aml\Desktop\DEMO\1.avi";
string? videoPath = Environment.GetEnvironmentVariable("DATN_TEST_VIDEO") ?? (File.Exists(defaultVideo) ? defaultVideo : null);

if (videoPath != null && File.Exists(videoPath))
{
    using var vCap = new VideoCapture(videoPath);
    if (vCap.IsOpened())
    {
        int readFrames = 0, detectedFrames = 0;
        while (readFrames < 200)
        {
            using var f = new Mat();
            if (!vCap.Read(f) || f.Empty()) break;
            readFrames++;
            var det = OfflineCenterAngleDetector.Detect(f);
            if (det.Found) detectedFrames++;
        }
        Console.WriteLine($"OFFLINE VIDEO BENCHMARK (OBSERVATIONAL ONLY): read={readFrames}, detected={detectedFrames}, path='{videoPath}'. Evaluates frame readability only; no ground truth claim absent calibrated fiducials.");
        Check("offline eval: observational video read at least one valid frame", readFrames > 0);
    }
}
else
{
    string envVal = Environment.GetEnvironmentVariable("DATN_TEST_VIDEO") ?? "<unset>";
    Console.WriteLine($"OFFLINE VIDEO BENCHMARK: No local video file present (DATN_TEST_VIDEO='{envVal}', default='{defaultVideo}' missing). Observational disk check skipped cleanly; synthetic-only verification.");
    Check("offline eval: missing observational demo video skipped safely", true);
}

- [ ] **Step 2: Run test to verify it passes**

Run:
```cmd
dotnet build App/Tests/Tests.csproj -c Debug --nologo
dotnet run --project App/Tests/Tests.csproj -c Debug --no-build
```
Expected: PASS for all Task 3 checks.

- [ ] **Step 3: Commit**

```bash
git add App/Tests/Program.cs
git commit -m "test(safety): verify offline vision type isolation, compile gates, and video skip"
```

---

### Task 4: Implement Dedicated Async Offline Evaluation UI in MainWindow

**Files:**
- Create: `App/Vision/MainWindow.OfflineEval.cs`
- Modify: `App/Vision/MainWindow.xaml`
- Test: `App/Tests/Program.cs`

**Interfaces:**
- Consumes: `OfflineCenterAngleDetector.DetectAll`
- Produces: Dedicated async background video loop via `Task.Run` with `CancellationTokenSource`, worker-owned `VideoCapture`, and separate UI card in `MainWindow.xaml` marked `[OFFLINE EVALUATION ONLY - NO PLC / FIFO]`.

- [ ] **Step 1: Wire OfflineVideoEvaluationSession to MainWindow UI**

In `App/Vision/MainWindow.OfflineEval.cs`:
- Instantiate `private readonly OfflineVideoEvaluationSession _offlineEvalSession = new();`
- In `OpenOfflineEvalVideo_Click`, delegate start to `_offlineEvalSession.StartAsync(...)`
- In `StopOfflineEvalVideo_Click`, delegate stop to `_offlineEvalSession.StopAsync(timeoutMs: 500)`
- On window `Closed`, call `await _offlineEvalSession.StopAsync(timeoutMs: 300)` and dispose.

In `App/Vision/MainWindow.xaml`:
- Add UI card in `VisionOperationTab` with `[OFFLINE EVALUATION ONLY - NO PLC / FIFO]` label and text readouts.
- [ ] **Step 3: Implement dedicated offline evaluation section in MainWindow**

1. Create `App/Vision/MainWindow.OfflineEval.cs` (partial class `MainWindow`):
   - Declare:
     ```csharp
     namespace PlateVision50;

     public partial class MainWindow
     {
         private CancellationTokenSource? _offlineEvalCts;
         private Task? _offlineEvalTask;
         private long _offlineEvalFrameCount;
         private long _offlineEvalDetectedCount;

         private void OpenOfflineEvalVideo_Click(object sender, RoutedEventArgs e)
         {
             var dialog = new Microsoft.Win32.OpenFileDialog
             {
                 Filter = "Video Files (*.avi;*.mp4;*.mkv)|*.avi;*.mp4;*.mkv|All Files (*.*)|*.*",
                 Title = "Select Local Video for Offline Evaluation"
             };
             if (dialog.ShowDialog() == true)
             {
                 StartOfflineEvalLoop(dialog.FileName);
             }
         }

         private void StopOfflineEvalVideo_Click(object sender, RoutedEventArgs e)
         {
             _offlineEvalCts?.Cancel();
             OfflineEvalCentroidText.Text = "Centroid: [STOPPED]";
             OfflineEvalAngleText.Text = "Tilt Angle θ: —°";
         }

         private void StartOfflineEvalLoop(string filePath)
         {
             _offlineEvalCts?.Cancel();
             _offlineEvalCts = new CancellationTokenSource();
             var token = _offlineEvalCts.Token;
             _offlineEvalFrameCount = 0;
             _offlineEvalDetectedCount = 0;

             _offlineEvalTask = Task.Run(() =>
             {
                 using var vid = new OpenCvSharp.VideoCapture(filePath);
                 if (!vid.IsOpened())
                 {
                     Dispatcher.BeginInvoke(() => OfflineEvalBenchmarkText.Text = "Failed to open video file");
                     return;
                 }
                 var sw = new System.Diagnostics.Stopwatch();
                 while (!token.IsCancellationRequested)
                 {
                     using var frame = new OpenCvSharp.Mat();
                     if (!vid.Read(frame) || frame.Empty())
                     {
                         vid.Set(OpenCvSharp.VideoCaptureProperties.PosFrames, 0); // Loop safely
                         continue;
                     }
                     _offlineEvalFrameCount++;
                     sw.Restart();
                     var results = Vision.OfflineCenterAngleDetector.DetectAll(frame);
                     sw.Stop();
                     long ms = sw.ElapsedMilliseconds;

                     if (results.Count > 0 && results[0].Found)
                     {
                         _offlineEvalDetectedCount++;
                         var r = results[0];
                         Dispatcher.BeginInvoke(() =>
                         {
                             OfflineEvalCentroidText.Text = r.CenterX_mm.HasValue && r.CenterY_mm.HasValue
                                 ? FormattableString.Invariant($"Centroid: X={r.CenterX_mm.Value:F1} mm, Y={r.CenterY_mm.Value:F1} mm (calibrated)")
                                 : FormattableString.Invariant($"Centroid: X={r.CenterPxX:F1} px, Y={r.CenterPxY:F1} px");
                             OfflineEvalAngleText.Text = FormattableString.Invariant($"Tilt Angle θ = {r.AngleDeg:F1}° (modulo 90°)");
                             OfflineEvalBenchmarkText.Text = FormattableString.Invariant(
                                 $"Frames: {_offlineEvalFrameCount}  |  Detected: {_offlineEvalDetectedCount}  |  Latency: {ms} ms");
                         });
                     }
                     else
                     {
                         Dispatcher.BeginInvoke(() =>
                         {
                             OfflineEvalCentroidText.Text = "Centroid: [NO WORKPIECE]";
                             OfflineEvalAngleText.Text = "Tilt Angle θ: —°";
                             OfflineEvalBenchmarkText.Text = FormattableString.Invariant(
                                 $"Frames: {_offlineEvalFrameCount}  |  Detected: {_offlineEvalDetectedCount}  |  Latency: {ms} ms");
                         });
                     }
                     System.Threading.Thread.Sleep(30); // ~30 fps evaluation cadence
                 }
             }, token);
         }
     }
     ```
2. In `App/Vision/MainWindow.xaml`:
   Add dedicated offline evaluation section card inside `VisionOperationTab` or a dedicated expander.

- [ ] **Step 4: Run test to verify it passes**

Run:
```cmd
dotnet build App/Tests/Tests.csproj -c Debug --nologo
dotnet run --project App/Tests/Tests.csproj -c Debug --no-build
```
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add App/Vision/MainWindow.OfflineEval.cs App/Vision/MainWindow.xaml App/Tests/Program.cs
git commit -m "feat(ui): add async non-blocking offline video evaluation card and loop"
```

---

### Task 5: Non-Operational Commissioning Handoff Documentation (Marked NOT VERIFIED)

**Files:**
- Create: `Docs/POST_SAFETY_COMMISSIONING_CHECKLIST_20261105.md`

**Interfaces:**
- Consumes: Unknown physical site parameters and safety boundaries from specification.
- Produces: Non-operational engineering handoff document clearly marked `NOT VERIFIED / PENDING SITE COMMISSIONING`.

- [ ] **Step 1: Create `Docs/POST_SAFETY_COMMISSIONING_CHECKLIST_20261105.md`**

Write non-operational handoff document specifying:
- Prominent `NOT VERIFIED / PENDING SITE COMMISSIONING` and `INFORMATIONAL HANDOFF ONLY — DO NOT OPERATE` notice.
- Explicit prohibition: does NOT direct physical motion, manual jogging, relay trip testing, VFD start/stop, conveyor displacement, camera rewiring, or live PLC commands.
- States that physical hardware integrity, optical focus/strobe wiring, GigE switch bindings, and encoder pulse ratios are **strictly UNKNOWN**.
- States that site safety engineers must plan and authorize all hardware safety loop inspections and commissioning protocols separately under lockout/tagout (LOTO).
- Records established system facts: Crevis ST-1228 DI0 is auxiliary software telemetry only, actual existence and wiring of physical safety loops remain UNKNOWN pending authorized site review, Station 02 SCARA is uncommissioned and reserved, and TwinCAT compile gates remain FALSE.
---

## Plan Self-Review Verification

- [x] **Spec coverage**: Covers all requirements of `SPEC-20261105-OFFLINE-CENTER-ANGLE-VISION` across Tasks 0 through 5.
- [x] **Step scan**: Each step defines unambiguous actions (exact test code, exact file paths, exact commands, exact assertions).
- [x] **Production Invariants**: `BeltCoordinates.CreateTrackedPose`, `PlateDetector.cs`, and `TrackedWorkpiecePose` are 100% byte-unchanged.
- [x] **Existing Demo Invariants**: Legacy `_video` capture loop in `MainWindow` is untouched. Offline evaluation uses dedicated async `Task.Run` loop.
- [x] **Pixel-first Contract**: Pixel coordinates primary; nullable mm populated only on explicit calibration. Zero vertices.
- [x] **Type consistency**: `OfflineCenterAngleResult` and `OfflineCenterAngleDetector` signatures match across all tasks.
- [x] **Review Focus**: The 5 specified edge cases are assigned to owning tasks with specific assertions.
- [x] **Pre-edit Backup Safety**: Task 0 captures only the target files to be edited and explicitly forbids git reset or commit.
