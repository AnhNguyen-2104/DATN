using System;
using PlateVision50.Vision;

namespace PlateVision50.Tests;

public static class CameraViewPolicyTests
{
    public static (int Passed, int Failed) RunAll()
    {
        int passed = 0, failed = 0;
        void Run(string name, Action test)
        {
            try { test(); passed++; Console.WriteLine("PASS " + name); }
            catch (Exception ex) { failed++; Console.WriteLine($"FAIL {name}: {ex.GetType().Name}: {ex.Message}"); }
        }
        void Expect(bool value, string message) { if (!value) throw new Exception(message); }

        Run("Freshness requires open, a received frame and age <= stale window", () =>
        {
            var now = new DateTime(2026, 12, 15, 0, 0, 0, DateTimeKind.Utc);
            Expect(CameraViewPolicy.IsFresh(true, 5, now.AddSeconds(-1), now), "fresh frame must be fresh");
            Expect(!CameraViewPolicy.IsFresh(false, 5, now.AddSeconds(-1), now), "closed camera must not be fresh");
            Expect(!CameraViewPolicy.IsFresh(true, 0, now, now), "no frame yet must not be fresh");
            Expect(!CameraViewPolicy.IsFresh(true, 5, now.AddSeconds(-3.001), now), "stale frame must not be fresh");
            Expect(!CameraViewPolicy.IsFresh(true, 5, now.AddSeconds(1), now), "future timestamp must not be fresh");
        });

        Run("START allowed for video, or CAM1 fresh at VIEW CAM1 only", () =>
        {
            Expect(CameraViewPolicy.CanStartTracking(true, 1, false, false), "video tracking must stay available");
            Expect(CameraViewPolicy.CanStartTracking(false, 0, true, true), "fresh CAM1 at VIEW CAM1 must allow START");
            Expect(!CameraViewPolicy.CanStartTracking(false, 1, true, true), "VIEW CAM2 must not allow CAM1 tracking");
            Expect(!CameraViewPolicy.CanStartTracking(false, 0, true, false), "stale CAM1 must not allow START");
            Expect(!CameraViewPolicy.CanStartTracking(false, 0, false, false), "closed CAM1 must not allow START");
        });

        Run("Detection runs only for CAM1 fresh at VIEW CAM1, never for CAM2", () =>
        {
            Expect(CameraViewPolicy.ShouldRunDetection(false, 0, true, 0, true), "CAM1 main fresh tracking must detect");
            Expect(!CameraViewPolicy.ShouldRunDetection(false, 0, true, 1, true), "CAM2 secondary must never run detection");
            Expect(!CameraViewPolicy.ShouldRunDetection(false, 1, true, 1, true), "CAM2 main is view-only");
            Expect(!CameraViewPolicy.ShouldRunDetection(false, 1, true, 0, true), "CAM2 view must not run CAM1 detection");
            Expect(!CameraViewPolicy.ShouldRunDetection(false, 0, true, 0, false), "stale CAM1 must fail closed");
            Expect(!CameraViewPolicy.ShouldRunDetection(false, 0, false, 0, true), "stopped tracking must not detect");
            Expect(!CameraViewPolicy.ShouldRunDetection(true, 0, true, 0, true), "camera detection must not run while video mode is active");
        });

        Run("Secondary preview shows only a fresh non-selected camera", () =>
        {
            Expect(CameraViewPolicy.ShouldShowSecondary(1, 0, true, true), "fresh CAM2 secondary must show");
            Expect(!CameraViewPolicy.ShouldShowSecondary(1, 0, true, false), "stale CAM2 secondary must hide");
            Expect(!CameraViewPolicy.ShouldShowSecondary(0, 0, true, true), "selected camera is not secondary");
            Expect(!CameraViewPolicy.ShouldShowSecondary(1, 0, false, true), "closed camera is not shown");
        });

        Run("View selection falls back to an open slot or keeps selection when none open", () =>
        {
            Expect(CameraViewPolicy.ResolveViewAfterConnect(0, new[] { true, true }) == 0, "keep open requested view");
            Expect(CameraViewPolicy.ResolveViewAfterConnect(1, new[] { true, false }) == 0, "fall back to open CAM1");
            Expect(CameraViewPolicy.ResolveViewAfterConnect(0, new[] { false, true }) == 1, "fall back to open CAM2");
            Expect(CameraViewPolicy.ResolveViewAfterConnect(1, new[] { false, false }) == 1, "keep selection when none open");
        });

        return (passed, failed);
    }
}
