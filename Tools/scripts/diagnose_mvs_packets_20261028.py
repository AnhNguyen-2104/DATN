import ctypes, os, socket, struct, threading, time
from ctypes import c_char_p, c_int, c_uint, c_void_p, POINTER, byref
wpcap=ctypes.CDLL(r"C:\Windows\System32\wpcap.dll")
wpcap.pcap_open_live.argtypes=[c_char_p,c_int,c_int,c_int,c_void_p]
wpcap.pcap_open_live.restype=c_void_p
wpcap.pcap_next_ex.argtypes=[c_void_p,POINTER(c_void_p),POINTER(c_void_p)]
wpcap.pcap_next_ex.restype=c_int
wpcap.pcap_close.argtypes=[c_void_p]
class Timeval(ctypes.Structure):
    _fields_=[('tv_sec',ctypes.c_long),('tv_usec',ctypes.c_long)]
class PcapHdr(ctypes.Structure):
    _fields_=[('ts',Timeval),('caplen',c_uint),('len',c_uint)]
nics={
  "ETH2":r"\Device\NPF_{F5635EBB-457E-489D-BEEA-AD102C3B63B2}",
  "ETH3":r"\Device\NPF_{F98C7304-91D7-42CB-B20A-5ACDEB311C54}"
}
results={}
def collect(nic,dev):
    err=ctypes.create_string_buffer(256)
    h=wpcap.pcap_open_live(dev.encode(),1514,0,200,err)
    if not h:
        results[nic]="PCAP_OPEN_FAIL "+err.value.decode(errors='replace')
        return
    lines=[]
    try:
        until=time.monotonic()+7.0
        while time.monotonic()<until:
            hp=c_void_p(); pkt=c_void_p()
            ret=wpcap.pcap_next_ex(h,byref(hp),byref(pkt))
            if ret==0:continue
            if ret<0:lines.append("READ_ERROR "+str(ret));break
            hdr=ctypes.cast(hp,POINTER(PcapHdr)).contents
            raw=ctypes.string_at(pkt,min(hdr.caplen,1514))
            if len(raw)<42:continue
            offset=14
            ether=raw[12:14]
            if ether==b'\x81\x00' and len(raw)>46:offset=18;ether=raw[16:18]
            if ether!=b'\x08\x00':continue
            ip=raw[offset:]
            ihl=(ip[0]&15)*4
            if len(ip)<ihl+8 or ip[9]!=17:continue
            src=socket.inet_ntoa(ip[12:16]);dst=socket.inet_ntoa(ip[16:20])
            srcport,dstport=struct.unpack('!HH',ip[ihl:ihl+4])
            if not (srcport==3956 or dstport==3956):continue
            payload=ip[ihl+8:ihl+16].hex()
            lines.append(f"{src}:{srcport} > {dst}:{dstport} GVCP={payload} bytes={len(raw)}")
            if len(lines)>=20:break
    finally:
        wpcap.pcap_close(h)
    results[nic]=lines
threads=[threading.Thread(target=collect,args=(name,dev),daemon=True) for name,dev in nics.items()]
for t in threads:t.start()
time.sleep(1.0)
libdir=r"C:\Program Files (x86)\Common Files\MVS\Runtime\Win64_x64"
os.add_dll_directory(libdir)
lib=ctypes.WinDLL(os.path.join(libdir,"MvCameraControl.dll"))
buf=ctypes.create_string_buffer(8192)
lib.MV_CC_EnumDevices.argtypes=[ctypes.c_uint,ctypes.c_void_p]
lib.MV_CC_EnumDevices.restype=ctypes.c_int
print("HIK_SDK_ENUM_BEFORE")
ret=lib.MV_CC_EnumDevices(1,byref(buf))
print("HIK_SDK_ENUM_RESULT",hex(ctypes.c_uint(ret).value),ctypes.c_uint.from_buffer(buf).value)
for t in threads:t.join(timeout=9)
for nic,data in results.items():
    print("CAPTURE",nic,"COUNT",len(data) if isinstance(data,list) else "FAIL")
    for line in data:print(" ",line)
