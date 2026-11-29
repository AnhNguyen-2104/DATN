param([int]$ProcId = 43688, [long]$Root = 0, [int]$MaxDepth = 6)

Add-Type @"
using System;
using System.Text;
using System.Runtime.InteropServices;
using System.Collections.Generic;
public class G3T {
  public delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr p, EnumProc cb, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr l);
  [DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern int GetWindowTextW(IntPtr h,StringBuilder s,int n);
  [DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern int GetClassNameW(IntPtr h,StringBuilder s,int n);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h,out RECT r);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsWindowEnabled(IntPtr h);
  [DllImport("user32.dll")] public static extern IntPtr GetParent(IntPtr h);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h,out uint pid);
  [DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr h,uint c);
  [StructLayout(LayoutKind.Sequential)] public struct RECT{public int L,T,R,B;}
  static List<string> o; static IntPtr root; static int maxd;
  static string Clean(string s){ return s==null?"":s.Replace("\r"," ").Replace("\n"," ").Replace("\t"," "); }
  static int Depth(IntPtr h){
    int d=0; IntPtr p=h;
    while(d<80){ IntPtr par=GetParent(p); if(par==IntPtr.Zero) return -1; d++; if(par==root) return d; p=par; }
    return -1;
  }
  static bool Cb(IntPtr h, IntPtr l){
    int d=Depth(h); if(d<0 || d>maxd) return true;
    var t=new StringBuilder(1024); GetWindowTextW(h,t,1024);
    var c=new StringBuilder(256); GetClassNameW(h,c,256);
    RECT r; GetWindowRect(h,out r);
    uint pid; GetWindowThreadProcessId(h,out pid);
    o.Add(new string(' ',d*2)+"d"+d+" h="+h.ToInt64()+" pid="+pid+" vis="+(IsWindowVisible(h)?1:0)+" en="+(IsWindowEnabled(h)?1:0)+" cls="+c+" txt='"+Clean(t.ToString())+"' rect="+r.L+","+r.T+","+(r.R-r.L)+"x"+(r.B-r.T));
    return true;
  }
  public static List<string> Children(IntPtr r, int md){ root=r; maxd=md; o=new List<string>(); EnumChildWindows(r,Cb,IntPtr.Zero); return o; }
  public static List<string> Top(uint pidTarget){
    var list=new List<string>();
    EnumWindows((h,l)=>{
      uint pid; GetWindowThreadProcessId(h,out pid);
      if(pid==pidTarget){
        var t=new StringBuilder(1024); GetWindowTextW(h,t,1024);
        var c=new StringBuilder(256); GetClassNameW(h,c,256);
        RECT r; GetWindowRect(h,out r);
        IntPtr own=GetWindow(h,4); /*GW_OWNER*/
        list.Add("h="+h.ToInt64()+" vis="+(IsWindowVisible(h)?1:0)+" en="+(IsWindowEnabled(h)?1:0)+" owner="+own.ToInt64()+" cls="+c+" txt='"+Clean(t.ToString())+"' rect="+r.L+","+r.T+","+(r.R-r.L)+"x"+(r.B-r.T));
      }
      return true;}, IntPtr.Zero);
    return list;
  }
}
"@

if ($Root -eq 0) {
  $p = Get-Process -Id $ProcId -ErrorAction SilentlyContinue
  if ($p) { $Root = [long]$p.MainWindowHandle }
}
"ROOT=$Root PID=$ProcId MAXDEPTH=$MaxDepth"
"=== TOP-LEVEL WINDOWS OF PID $ProcId ==="
[G3T]::Top([uint32]$ProcId) | ForEach-Object { $_ }
""
"=== CHILD WINDOW TREE OF $Root (depth<=$MaxDepth) ==="
[G3T]::Children([IntPtr]$Root, $MaxDepth) | ForEach-Object { $_ }
