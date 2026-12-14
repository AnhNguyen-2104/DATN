using System;
using System.Reflection;
using System.Threading.Tasks;
using PlateVision50.Vision;

namespace PlateVision50.Tests;

public static class CameraDisposeTests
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

        Run("Busy frame worker keeps the native handle and reports failure", () =>
        {
            var cam = new HikDirectIpCamera("192.168.102.3", "192.168.102.20");
            var pending = new TaskCompletionSource();
            var type = typeof(HikDirectIpCamera);
            const BindingFlags flags = BindingFlags.NonPublic | BindingFlags.Instance;
            type.GetField("_worker", flags)!.SetValue(cam, pending.Task);
            type.GetField("_opened", flags)!.SetValue(cam, true);
            type.GetField("_grabbing", flags)!.SetValue(cam, true);

            bool disposed = cam.TryDispose(TimeSpan.FromMilliseconds(50), out var error);

            Expect(!disposed, "a still-running worker must not be reported as disposed");
            Expect(cam.IsOpen, "the camera must stay owned while its worker is busy");
            Expect(error.Contains("still open", StringComparison.OrdinalIgnoreCase),
                "busy error must state that the native handle is still open");
        });

        return (passed, failed);
    }
}
