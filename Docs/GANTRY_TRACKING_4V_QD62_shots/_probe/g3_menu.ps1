param([long]$Hwnd = 5638846, [string]$Out = 'E:\Orca\DATN\Docs\GANTRY_TRACKING_4V_QD62_shots\05_menu.txt')

Add-Type @"
using System;
using System.Text;
using System.Runtime.InteropServices;
using System.Collections.Generic;
public class G3M {
  [DllImport("user32.dll")] public static extern IntPtr GetMenu(IntPtr h);
  [DllImport("user32.dll")] public static extern int GetMenuItemCount(IntPtr m);
  [DllImport("user32.dll")] public static extern IntPtr GetSubMenu(IntPtr m, int i);
  [DllImport("user32.dll")] public static extern uint GetMenuItemID(IntPtr m, int i);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetMenuStringW(IntPtr m, uint id, StringBuilder s, int n, uint f);
  [DllImport("user32.dll")] public static extern uint GetMenuState(IntPtr m, uint id, uint f);
  const uint MF_BYPOSITION = 0x400;
  const uint MF_POPUP = 0x10;
  const uint MF_SEPARATOR = 0x800;
  static List<string> o;
  static string Clean(string s){ return s==null?"":s.Replace("\r"," ").Replace("\n"," ").Replace("\t"," "); }
  static void Walk(IntPtr m, int depth){
    if(m==IntPtr.Zero || depth>5) return;
    int cnt=GetMenuItemCount(m);
    for(int i=0;i<cnt;i++){
      var sb=new StringBuilder(1024);
      int len=GetMenuStringW(m,(uint)i,sb,1024,MF_BYPOSITION);
      uint st=GetMenuState(m,(uint)i,MF_BYPOSITION);
      uint id=GetMenuItemID(m,i);
      IntPtr sub=GetSubMenu(m,i);
      bool popup=((st & MF_POPUP)!=0);
      bool sep=((st & MF_SEPARATOR)!=0);
      string pad=new string(' ', depth*2);
      o.Add(pad+"pos="+i+" id="+id+" state=0x"+st.ToString("X")+" popup="+(popup?1:0)+" sep="+(sep?1:0)+" text='"+Clean(sb.ToString())+"'");
      if(sub!=IntPtr.Zero) Walk(sub, depth+1);
    }
  }
  public static List<string> Go(IntPtr h){
    o=new List<string>();
    IntPtr m=GetMenu(h);
    o.Add("HMENU="+m.ToInt64());
    if(m==IntPtr.Zero){ return o; }
    o.Add("TOPMENU_COUNT="+GetMenuItemCount(m));
    Walk(m,0);
    return o;
  }
}
"@

[G3M]::Go([IntPtr]$Hwnd) | ForEach-Object { $_ }
