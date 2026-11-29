param([int]$Gantry = 43688, [int]$Scara = 43792, [long]$GantryHwnd = 5638846, [long]$ScaraHwnd = 462900)

Add-Type @"
using System;
using System.Text;
using System.Runtime.InteropServices;
public class IP {
  [DllImport("user32.dll")] public static extern int GetSystemMetrics(int i);
  [DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern IntPtr OpenInputDesktop(uint f, bool inherit, uint access);
  [DllImport("user32.dll")] public static extern bool CloseDesktop(IntPtr h);
  [DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern bool GetUserObjectInformationW(IntPtr h, int i, StringBuilder s, int n, out int needed);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern int GetClassNameW(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern int GetWindowTextW(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsZoomed(IntPtr h);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT p);
  [DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(POINT p);
  [DllImport("user32.dll")] public static extern IntPtr GetAncestor(IntPtr h, uint ga);
  public static string Info(IntPtr h){
    if(h==IntPtr.Zero) return "hwnd=0";
    var c=new StringBuilder(256); GetClassNameW(h,c,256);
    var t=new StringBuilder(512); GetWindowTextW(h,t,512);
    uint pid; GetWindowThreadProcessId(h,out pid);
    RECT r; GetWindowRect(h,out r);
    return "hwnd="+h.ToInt64()+" pid="+pid+" class='"+c+"' title='"+t+"' rect="+r.L+","+r.T+","+(r.R-r.L)+"x"+(r.B-r.T)+" vis="+IsWindowVisible(h)+" iconic="+IsIconic(h)+" zoomed="+IsZoomed(h);
  }
  public static string At(int x,int y){
    POINT p; p.X=x; p.Y=y;
    IntPtr h=WindowFromPoint(p);
    IntPtr root=GetAncestor(h,2);
    return "point="+x+","+y+"  hit="+Info(h)+"  || ROOT="+Info(root);
  }
  public static string Desktop(){
    IntPtr h=OpenInputDesktop(0,false,0x0001);
    if(h==IntPtr.Zero) return "OPEN_FAIL err="+Marshal.GetLastWin32Error();
    var sb=new StringBuilder(256); int n;
    bool ok=GetUserObjectInformationW(h,2,sb,512,out n);
    string name=ok?sb.ToString():"<namefail>";
    CloseDesktop(h);
    return "OPEN_OK name='"+name+"'";
  }
  public static string Cur(){ POINT p; bool ok=GetCursorPos(out p); return "GetCursorPos ok="+ok+" -> "+p.X+","+p.Y; }
  public static string Move(int x,int y){ bool ok=SetCursorPos(x,y); return "SetCursorPos("+x+","+y+")="+ok; }
}
"@

"=== SM_REMOTESESSION ==="
"GetSystemMetrics(0x1000)=" + [IP]::GetSystemMetrics(0x1000)
"SM_CXSCREEN=" + [IP]::GetSystemMetrics(0) + "  SM_CYSCREEN=" + [IP]::GetSystemMetrics(1)
""
"=== OpenInputDesktop ==="
[IP]::Desktop()
""
"=== FOREGROUND WINDOW ==="
[IP]::Info([IP]::GetForegroundWindow())
""
"=== WINDOW RECTS ==="
"GANTRY(43688): " + [IP]::Info([IntPtr]$GantryHwnd)
"SCARA (43792): " + [IP]::Info([IntPtr]$ScaraHwnd)
""
"=== WINDOWFROMPOINT (read-only, current Z-order) ==="
[IP]::At(36,1047)    # GANTRY 'Project' menu centre
[IP]::At(213,1047)   # GANTRY 'Compile' menu centre
[IP]::At(580,1047)   # GANTRY 'Help' menu centre
[IP]::At(900,500)    # GANTRY editor area
""
"=== CURSOR / SetCursorPos TEST (single move, no click; restored) ==="
[IP]::Cur()
$before = $null
Add-Type -AssemblyName System.Drawing
# capture original coords via a second call
$p0 = New-Object IP+POINT
[void][IP]::GetCursorPos([ref]$p0)
$ox = $p0.X; $oy = $p0.Y
"ORIGINAL=" + $ox + "," + $oy
[IP]::Move(400,400)
Start-Sleep -Milliseconds 250
[IP]::Cur()
[IP]::Move($ox,$oy)
Start-Sleep -Milliseconds 150
"RESTORED: " + [IP]::Cur()
