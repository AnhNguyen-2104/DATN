param([long]$Hwnd = 854982, [int]$MaxDepth = 12)

Add-Type @"
using System;
using System.Text;
using System.Runtime.InteropServices;
public class TVR {
  [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint a, bool i, uint pid);
  [DllImport("kernel32.dll")] static extern IntPtr VirtualAllocEx(IntPtr ph, IntPtr addr, IntPtr size, uint type, uint prot);
  [DllImport("kernel32.dll")] static extern bool VirtualFreeEx(IntPtr ph, IntPtr addr, IntPtr size, uint type);
  [DllImport("kernel32.dll")] static extern bool WriteProcessMemory(IntPtr ph, IntPtr addr, byte[] buf, IntPtr size, out IntPtr written);
  [DllImport("kernel32.dll")] static extern bool ReadProcessMemory(IntPtr ph, IntPtr addr, byte[] buf, IntPtr size, out IntPtr read);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [StructLayout(LayoutKind.Sequential)]
  public struct TVITEMW {
    public uint mask;
    public IntPtr hItem;
    public uint state;
    public uint stateMask;
    public IntPtr pszText;
    public int cchTextMax;
    public int iImage;
    public int iSelectedImage;
    public int cChildren;
    public IntPtr lParam;
  }
  const uint TVM_GETNEXTITEM = 0x110A;
  const uint TVM_GETITEMW = 0x113E;
  const uint TVM_GETCOUNT = 0x1105;
  const int TVGN_ROOT=0, TVGN_NEXT=1, TVGN_PARENT=3, TVGN_CHILD=4;
  const uint TVIF_TEXT=0x0001, TVIF_STATE=0x0008, TVIF_CHILDREN=0x0040;
  const uint TVIS_EXPANDED=0x0020;
  static IntPtr ph; static IntPtr remoteItem; static IntPtr remoteText; const int TEXTBUF=4096;
  static int isize;
  static StringBuilder log = new StringBuilder();

  static string ReadText(){
    byte[] b=new byte[TEXTBUF]; IntPtr rd;
    if(!ReadProcessMemory(ph,remoteText,b,(IntPtr)TEXTBUF,out rd)) return "<readfail>";
    int n=(int)rd; if(n%2!=0) n--;
    string s=Encoding.Unicode.GetString(b,0,n);
    int z=s.IndexOf('\0'); if(z>=0) s=s.Substring(0,z);
    return s;
  }
  static int maxd;
  static IntPtr Next(IntPtr h,int flag,IntPtr item){ return SendMessage(h,(uint)TVM_GETNEXTITEM,(IntPtr)flag,item); }

  static TVITEMW Get(IntPtr h, IntPtr item){
    TVITEMW it=new TVITEMW();
    it.mask=TVIF_TEXT|TVIF_STATE|TVIF_CHILDREN;
    it.hItem=item; it.pszText=remoteText; it.cchTextMax=TEXTBUF/2; it.stateMask=TVIS_EXPANDED;
    IntPtr loc=Marshal.AllocHGlobal(isize);
    Marshal.StructureToPtr(it,loc,false);
    byte[] bytes=new byte[isize]; Marshal.Copy(loc,bytes,0,isize); Marshal.FreeHGlobal(loc);
    IntPtr wr; WriteProcessMemory(ph,remoteItem,bytes,(IntPtr)isize,out wr);
    SendMessage(h,TVM_GETITEMW,IntPtr.Zero,remoteItem);
    byte[] rb=new byte[isize]; IntPtr rd; ReadProcessMemory(ph,remoteItem,rb,(IntPtr)isize,out rd);
    IntPtr lb=Marshal.AllocHGlobal(isize); Marshal.Copy(rb,0,lb,isize);
    TVITEMW back=(TVITEMW)Marshal.PtrToStructure(lb,typeof(TVITEMW)); Marshal.FreeHGlobal(lb);
    return back;
  }

  static void Walk(IntPtr h, IntPtr item, int depth){
    int guard=0;
    while(item!=IntPtr.Zero && guard<100000){
      guard++;
      TVITEMW info=Get(h,item);
      string text=ReadText();
      bool exp=((info.state & TVIS_EXPANDED)!=0);
      log.Append(new string(' ',depth*2)+"d"+depth+" text='"+text.Replace("\r"," ").Replace("\n"," ").Replace("\t"," ")+"' children="+info.cChildren+" expanded="+(exp?1:0)+" item=0x"+item.ToInt64().ToString("X")+"\n");
      if(depth<maxd){
        IntPtr ch=Next(h,TVGN_CHILD,item);
        if(ch!=IntPtr.Zero) Walk(h,ch,depth+1);
      }
      item=Next(h,TVGN_NEXT,item);
    }
  }
  public static string Go(IntPtr h, int md){
    maxd=md;
    uint pid; GetWindowThreadProcessId(h,out pid);
    ph=OpenProcess(0x0438,false,pid);
    if(ph==IntPtr.Zero){ return "OPENPROCESS_FAIL pid="+pid; }
    isize=Marshal.SizeOf(typeof(TVITEMW));
    remoteItem=VirtualAllocEx(ph,IntPtr.Zero,(IntPtr)isize,0x3000,0x04);
    remoteText=VirtualAllocEx(ph,IntPtr.Zero,(IntPtr)TEXTBUF,0x3000,0x04);
    try{
      int total=(int)SendMessage(h,TVM_GETCOUNT,IntPtr.Zero,IntPtr.Zero);
      log.Append("TVM_GETCOUNT="+total+" structSize="+isize+" ptrSize="+IntPtr.Size+"\n");
      IntPtr root=Next(h,TVGN_ROOT,IntPtr.Zero);
      log.Append("ROOT_ITEM=0x"+root.ToInt64().ToString("X")+"\n");
      Walk(h,root,0);
    } finally {
      VirtualFreeEx(ph,remoteItem,IntPtr.Zero,0x8000);
      VirtualFreeEx(ph,remoteText,IntPtr.Zero,0x8000);
    }
    return log.ToString();
  }
}
"@

[TVR]::Go([IntPtr]$Hwnd, $MaxDepth)
