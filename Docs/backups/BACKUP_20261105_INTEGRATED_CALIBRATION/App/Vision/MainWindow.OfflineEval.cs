using OpenCvSharp;
using OpenCvSharp.WpfExtensions;
using PlateVision50.Vision;
using System;
using System.Windows;
using System.Windows.Media.Imaging;

namespace PlateVision50;

public partial class MainWindow
{
    private readonly OfflineVideoEvaluationSession _offlineEvalSession = new();
    private bool _offlineEvalWindowHooked;
    private volatile bool _isWindowClosed;

    private void EnsureWindowHooked()
    {
        if (!_offlineEvalWindowHooked)
        {
            this.Closing += (s, e) =>
            {
                _isWindowClosed = true;
                _offlineEvalSession.Cancel();
                try
                {
                    _offlineEvalSession.WorkerTask?.Wait(200);
                }
                catch { }
            };
            _offlineEvalWindowHooked = true;
        }
    }

    private async void OpenOfflineEvalVideo_Click(object sender, RoutedEventArgs e)
    {
        EnsureWindowHooked();
        var dialog = new Microsoft.Win32.OpenFileDialog
        {
            Filter = "Video Files (*.avi;*.mp4;*.mkv)|*.avi;*.mp4;*.mkv|All Files (*.*)|*.*",
            Title = "Select Local Video for Offline Evaluation"
        };
        if (dialog.ShowDialog() == true)
        {
            await _offlineEvalSession.StopAsync(timeoutMs: 300);
            string path = dialog.FileName;

            bool started = await _offlineEvalSession.StartAsync(
                () => new OpenCvVideoFrameSource(path),
                eval =>
                {
                    // Guard worker: drop immediately if window is closed or generation is stale
                    if (_isWindowClosed || eval.Generation != _offlineEvalSession.CurrentGeneration)
                    {
                        eval.AnnotatedOverlayMat?.Dispose();
                        return;
                    }

                    BitmapSource? bmp = null;
                    if (eval.AnnotatedOverlayMat != null && !eval.AnnotatedOverlayMat.Empty())
                    {
                        bmp = BitmapSourceConverter.ToBitmapSource(eval.AnnotatedOverlayMat);
                        bmp.Freeze();
                        eval.AnnotatedOverlayMat.Dispose(); // Dispose native Mat on worker thread after frozen conversion
                    }

                    Dispatcher.BeginInvoke(() =>
                    {
                        // Guard UI: check generation and closed state only (NOT IsRunning, ensuring final EOF frames render)
                        if (_isWindowClosed || eval.Generation != _offlineEvalSession.CurrentGeneration)
                        {
                            return;
                        }

                        if (bmp != null)
                        {
                            OfflineEvalPreview.Source = bmp;
                        }

                        if (eval.Result.Found)
                        {
                            OfflineEvalCentroidText.Text = FormattableString.Invariant(
                                $"Centroid: X={eval.Result.CenterPxX:F1} px, Y={eval.Result.CenterPxY:F1} px");
                            OfflineEvalAngleText.Text = FormattableString.Invariant(
                                $"Tilt Angle θ = {eval.Result.AngleDeg:F1}° (modulo 90°)");
                        }
                        else
                        {
                            OfflineEvalCentroidText.Text = "Centroid: [NO WORKPIECE]";
                            OfflineEvalAngleText.Text = "Tilt Angle θ: —°";
                        }

                        OfflineEvalBenchmarkText.Text = FormattableString.Invariant(
                            $"Frames: {eval.FrameIndex}  |  Detected: {eval.DetectedCount}  |  Latency: {eval.ProcessingLatencyMs} ms");
                    });
                },
                status =>
                {
                    if (_isWindowClosed) return;
                    Dispatcher.BeginInvoke(() =>
                    {
                        if (!_isWindowClosed)
                        {
                            OfflineEvalBenchmarkText.Text = status;
                        }
                    });
                },
                frameThrottleMs: 33,
                generateOverlay: true);

            if (!started)
            {
                OfflineEvalBenchmarkText.Text = "Previous evaluation worker still stopping; please wait.";
            }
        }
    }

    private async void StopOfflineEvalVideo_Click(object sender, RoutedEventArgs e)
    {
        await _offlineEvalSession.StopAsync(timeoutMs: 500);
        if (!_isWindowClosed)
        {
            OfflineEvalCentroidText.Text = "Centroid: [STOPPED]";
            OfflineEvalAngleText.Text = "Tilt Angle θ: —°";
        }
    }
}
