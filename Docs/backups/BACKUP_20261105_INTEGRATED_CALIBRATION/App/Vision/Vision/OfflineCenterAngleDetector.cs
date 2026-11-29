using OpenCvSharp;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;

namespace PlateVision50.Vision;

/// <summary>
/// Dedicated offline-only evaluation result.
/// Pixel coordinates are strictly primary; millimeter values are kept null in this evaluator
/// to avoid stale calibration and motion implications.
/// Zero vertex collections, zero synthetic glue points, zero production pose types.
/// </summary>
public sealed record OfflineCenterAngleResult(
    bool Found,
    double CenterPxX,
    double CenterPxY,
    double AngleDeg,          // Normalized modulo 90 into [-45.0, +45.0) degrees in image space
    double? CenterX_mm,       // Strictly null in offline evaluator to prevent motion implications
    double? CenterY_mm,       // Strictly null in offline evaluator to prevent motion implications
    double? ThetaDeg,         // Strictly null in offline evaluator to prevent motion implications
    double? MmPerPixel,       // Strictly null in offline evaluator to prevent motion implications
    double Confidence,        // Quality metric from contour aspect ratio and fill factor
    Point2f[] OutlinePx,      // 4 corners of the RotatedRect in pixel space
    string Status)
{
    public static OfflineCenterAngleResult None(string status) =>
        new(false, 0.0, 0.0, 0.0, null, null, null, null, 0.0, Array.Empty<Point2f>(), status);
}

/// <summary>
/// Snapshot of a single evaluated frame delivered to UI or test listeners.
/// Latency reflects pure detection and overlay rendering time, excluding UI dispatch overhead.
/// </summary>
public sealed record OfflineFrameEvaluation(
    OfflineCenterAngleResult Result,
    int FrameIndex,
    int DetectedCount,
    long ProcessingLatencyMs,
    Mat? AnnotatedOverlayMat,
    int Generation);

/// <summary>
/// Abstraction for frame sources to enable deterministic lifecycle unit tests
/// without requiring a live camera or physical video file.
/// </summary>
public interface IOfflineFrameSource : IDisposable
{
    bool ReadNext(Mat frame);
}

/// <summary>
/// Dedicated frame source wrapping OpenCvSharp VideoCapture for local video files.
/// </summary>
public sealed class OpenCvVideoFrameSource : IOfflineFrameSource
{
    private readonly VideoCapture _capture;

    public OpenCvVideoFrameSource(string filePath)
    {
        _capture = new VideoCapture(filePath);
    }

    public bool IsOpened => _capture.IsOpened();

    public bool ReadNext(Mat frame)
    {
        return _capture.IsOpened() && _capture.Read(frame) && !frame.Empty();
    }

    public void Dispose()
    {
        _capture.Dispose();
    }
}

/// <summary>
/// Deterministic in-memory synthetic frame sequence for testing lifecycle,
/// finite EOF handling, and cancellation behavior.
/// </summary>
public sealed class SyntheticFrameSequence : IOfflineFrameSource
{
    private readonly List<Mat> _frames;
    private int _index;
    private bool _isDisposed;

    public SyntheticFrameSequence(IEnumerable<Mat> frames)
    {
        _frames = frames.Select(f => f.Clone()).ToList();
    }

    public int RemainingFrames => Math.Max(0, _frames.Count - _index);
    public bool IsDisposed => _isDisposed;

    public bool ReadNext(Mat frame)
    {
        if (_isDisposed || _index >= _frames.Count) return false;
        _frames[_index++].CopyTo(frame);
        return true;
    }

    public void Dispose()
    {
        _isDisposed = true;
        foreach (var f in _frames) f.Dispose();
        _frames.Clear();
    }
}

/// <summary>
/// Deterministic frame source that simulates a blocking I/O read.
/// Used for testing cancellation against a thread paused in a read operation.
/// </summary>
public sealed class BlockingFrameSource : IOfflineFrameSource
{
    private readonly ManualResetEventSlim _unblockSignal = new(false);
    private readonly Mat _sampleFrame;
    private int _readCount;
    private bool _isDisposed;

    public BlockingFrameSource(Mat? sample = null)
    {
        _sampleFrame = sample != null ? sample.Clone() : new Mat(new Size(800, 600), MatType.CV_8UC3, new Scalar(220, 220, 220));
        Cv2.Rectangle(_sampleFrame, new Rect(300, 200, 200, 200), new Scalar(50, 50, 50), -1);
    }

    public int ReadCount => _readCount;
    public bool IsDisposed => _isDisposed;

    public void Unblock() => _unblockSignal.Set();

    public bool ReadNext(Mat frame)
    {
        if (_isDisposed) return false;

        if (_readCount == 0)
        {
            _readCount++;
            _sampleFrame.CopyTo(frame);
            return true;
        }

        try
        {
            _unblockSignal.Wait();
            if (_isDisposed) return false;
            _readCount++;
            _sampleFrame.CopyTo(frame);
            return true;
        }
        catch (ObjectDisposedException)
        {
            return false;
        }
    }

    public void Dispose()
    {
        _isDisposed = true;
        _unblockSignal.Set();
        _unblockSignal.Dispose();
        _sampleFrame.Dispose();
    }
}

/// <summary>
/// Reusable, thread-safe session controller managing background evaluation workers,
/// finite EOF processing, overlap refusal, stale-generation suppression, and bounded stop.
/// Implements IAsyncDisposable to prevent disposal races.
/// </summary>
public sealed class OfflineVideoEvaluationSession : IAsyncDisposable, IDisposable
{
    private readonly SemaphoreSlim _gate = new(1, 1);
    private CancellationTokenSource? _cts;
    private Task? _workerTask;
    private int _generation;
    private volatile bool _isRunning;
    private readonly Func<Action, Task>? _workerScheduler;

    public bool IsRunning => _isRunning;
    public int CurrentGeneration => _generation;
    public Task? WorkerTask => _workerTask;

    public OfflineVideoEvaluationSession(Func<Action, Task>? workerScheduler = null)
    {
        _workerScheduler = workerScheduler;
    }
    public async Task<bool> StartAsync(
        Func<IOfflineFrameSource> sourceFactory,
        Action<OfflineFrameEvaluation> onFrame,
        Action<string>? onStatus = null,
        int frameThrottleMs = 0,
        bool generateOverlay = false)
    {
        await _gate.WaitAsync();
        try
        {
            // Strict overlap refusal: reject starting if previous worker is still running
            if (_workerTask != null && !_workerTask.IsCompleted)
            {
                onStatus?.Invoke("Previous evaluation worker still stopping; please wait.");
                return false;
            }

            // Release prior completed CTS to prevent resource leaks across sessions
            if (_workerTask != null && _workerTask.IsCompleted)
            {
                _cts?.Dispose();
                _cts = null;
                _workerTask = null;
            }

            int gen = Interlocked.Increment(ref _generation);
            _cts = new CancellationTokenSource();
            var token = _cts.Token;
            _isRunning = true;

            Action workerAction = () =>
            {
                IOfflineFrameSource? source = null;
                try
                {
                    if (token.IsCancellationRequested)
                    {
                        return; // Cancelled before start: skip work, proceed to finally
                    }
                    source = sourceFactory();
                    using var frame = new Mat();
                    int frameIndex = 0;
                    int detectedCount = 0;
                    var sw = new System.Diagnostics.Stopwatch();

                    while (!token.IsCancellationRequested)
                    {
                        if (!source.ReadNext(frame) || frame.Empty())
                        {
                            break; // Finite EOF reached naturally
                        }

                        frameIndex++;
                        sw.Restart();
                        var results = OfflineCenterAngleDetector.DetectAll(frame);
                        Mat? overlay = generateOverlay ? OfflineCenterAngleDetector.DrawOverlay(frame, results) : null;
                        sw.Stop();
                        long latencyMs = sw.ElapsedMilliseconds;

                        bool found = results.Count > 0 && results[0].Found;
                        if (found) detectedCount++;
                        var first = found ? results[0] : OfflineCenterAngleResult.None("No workpiece detected");

                        var snapshot = new OfflineFrameEvaluation(first, frameIndex, detectedCount, latencyMs, overlay, gen);

                        // Stale-generation result suppression: verify generation before publishing
                        if (gen == _generation)
                        {
                            onFrame(snapshot);
                        }
                        else
                        {
                            overlay?.Dispose();
                        }

                        if (frameThrottleMs > 0 && token.WaitHandle.WaitOne(frameThrottleMs))
                        {
                            break;
                        }
                    }

                    if (gen == _generation && !token.IsCancellationRequested)
                    {
                        onStatus?.Invoke("Completed");
                    }
                }
                catch (Exception ex)
                {
                    if (gen == _generation)
                    {
                        onStatus?.Invoke("Error: " + ex.Message);
                    }
                }
                finally
                {
                    _isRunning = false;
                    source?.Dispose();
                }
            };

            _workerTask = _workerScheduler != null
                ? _workerScheduler(workerAction)
                : Task.Run(workerAction);
            return true;
        }
        finally
        {
            _gate.Release();
        }
    }

    /// <summary>
    /// Synchronously cancels the session and increments the generation token.
    /// Used by window Closing handlers to halt background workers immediately without async delays.
    /// </summary>
    public void Cancel()
    {
        Interlocked.Increment(ref _generation);
        _cts?.Cancel();
    }

    public async Task StopAsync(int timeoutMs = 500)
    {
        await _gate.WaitAsync();
        try
        {
            // Invalidate pending callbacks immediately
            Interlocked.Increment(ref _generation);

            if (_cts != null)
            {
                _cts.Cancel();
                if (_workerTask != null)
                {
                    var delay = Task.Delay(timeoutMs);
                    var completed = await Task.WhenAny(_workerTask, delay);
                    if (completed == _workerTask)
                    {
                        try { await _workerTask; } catch { }
                        _cts.Dispose();
                        _cts = null;
                        _workerTask = null;
                    }
                    // If timeout expires on blocked native read, do not null out _workerTask:
                    // keeping _workerTask reference ensures StartAsync continues to refuse overlap.
                    // Do NOT dispose CTS or gate while worker is still active!
                }
                else
                {
                    _cts.Dispose();
                    _cts = null;
                }
            }
        }
        finally
        {
            _gate.Release();
        }
    }

    public async ValueTask DisposeAsync()
    {
        await StopAsync(300);
        await _gate.WaitAsync();
        try
        {
            // Dispose CTS and gate only if worker has finished
            if (_workerTask == null || _workerTask.IsCompleted)
            {
                _cts?.Dispose();
                _cts = null;
                _gate.Dispose();
            }
        }
        catch { }
    }

    public void Dispose()
    {
        DisposeAsync().AsTask().GetAwaiter().GetResult();
    }
}

/// <summary>
/// Offline-only adapter over existing PlateDetector.AnalyzeAll.
/// Does not duplicate contour or segmentation math; adapts PlateDetector without altering production code.
/// Completely strips synthetic GluePx and GlueMm.
/// </summary>
public static class OfflineCenterAngleDetector
{
    public static OfflineCenterAngleResult Detect(
        Mat image,
        double? fixedMmPerPixel = null,
        double? originPxX = null,
        double? originPxY = null,
        VisionOptions? options = null)
    {
        var all = DetectAll(image, fixedMmPerPixel, originPxX, originPxY, options);
        return all.Count > 0 ? all[0] : OfflineCenterAngleResult.None("No workpiece detected");
    }

    public static IReadOnlyList<OfflineCenterAngleResult> DetectAll(
        Mat image,
        double? fixedMmPerPixel = null,
        double? originPxX = null,
        double? originPxY = null,
        VisionOptions? options = null)
    {
        if (image == null || image.Empty() || image.Width < 100 || image.Height < 100)
            return Array.Empty<OfflineCenterAngleResult>();

        // Clone caller's VisionOptions to prevent mutating caller-supplied configuration instances
        var opt = options != null ? new VisionOptions
        {
            PlateSizeMm = options.PlateSizeMm,
            HolePitchMm = options.HolePitchMm,
            HoleDiameterMm = options.HoleDiameterMm,
            FixedMmPerPixel = options.FixedMmPerPixel,
            OriginPxX = options.OriginPxX,
            OriginPxY = options.OriginPxY,
            OffsetXmm = options.OffsetXmm,
            OffsetYmm = options.OffsetYmm,
            ThresholdMode = options.ThresholdMode,
            MinObjectAreaFraction = options.MinObjectAreaFraction
        } : new VisionOptions();

        if (fixedMmPerPixel.HasValue && fixedMmPerPixel.Value > 0)
        {
            opt.FixedMmPerPixel = fixedMmPerPixel.Value;
        }
        if (originPxX.HasValue && double.IsFinite(originPxX.Value))
        {
            opt.OriginPxX = originPxX.Value;
        }
        if (originPxY.HasValue && double.IsFinite(originPxY.Value))
        {
            opt.OriginPxY = originPxY.Value;
        }

        var detections = PlateDetector.AnalyzeAll(image, opt);
        if (detections.Count == 0)
            return Array.Empty<OfflineCenterAngleResult>();

        var results = new List<OfflineCenterAngleResult>(detections.Count);

        foreach (var p in detections)
        {
            if (!p.Found) continue;

            // Normalize tilt angle modulo 90 into [-45.0, +45.0)
            double normAngle = p.AngleDeg;
            while (normAngle >= 45.0) normAngle -= 90.0;
            while (normAngle < -45.0) normAngle += 90.0;

            // Pixel-only contract: millimeter fields strictly null to avoid motion implications
            results.Add(new OfflineCenterAngleResult(
                Found: true,
                CenterPxX: p.CenterPxX,
                CenterPxY: p.CenterPxY,
                AngleDeg: normAngle,
                CenterX_mm: null,
                CenterY_mm: null,
                ThetaDeg: null,
                MmPerPixel: null,
                Confidence: p.Confidence,
                OutlinePx: p.OutlinePx ?? Array.Empty<Point2f>(),
                Status: p.Status));
        }

        return results;
    }

    public static Mat DrawOverlay(Mat image, IReadOnlyList<OfflineCenterAngleResult> results)
    {
        var dst = image.Clone();
        for (int i = 0; i < results.Count; i++)
        {
            var r = results[i];
            if (!r.Found) continue;

            var green = new Scalar(80, 238, 128);
            if (r.OutlinePx != null && r.OutlinePx.Length == 4)
            {
                Point[] rect = Array.ConvertAll(r.OutlinePx, pt => new Point((int)Math.Round(pt.X), (int)Math.Round(pt.Y)));
                Cv2.Polylines(dst, new[] { rect }, true, green, 2);
            }

            var center = new Point((int)Math.Round(r.CenterPxX), (int)Math.Round(r.CenterPxY));
            Cv2.DrawMarker(dst, center, green, MarkerTypes.Cross, 22, 2);

            string caption = FormattableString.Invariant($"X={r.CenterPxX:F1}px Y={r.CenterPxY:F1}px theta={r.AngleDeg:F1}deg");

            Cv2.PutText(dst, caption, new Point(center.X + 12, center.Y - 12),
                HersheyFonts.HersheySimplex, 0.45, new Scalar(0, 0, 0), 3);
            Cv2.PutText(dst, caption, new Point(center.X + 12, center.Y - 12),
                HersheyFonts.HersheySimplex, 0.45, new Scalar(255, 255, 255), 1);
        }
        return dst;
    }
}
