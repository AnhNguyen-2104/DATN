from pathlib import Path
import sys, hashlib, difflib, re
p = Path(__file__).parent
sys.path.insert(0, r'E:\Orca\DATN\Docs\READONLY_MITSUBISHI_EVIDENCE_20261106\decoders')
from cfb import CFB
db = (p/'GX_snapshot'/'Robot_SCARA'/'_hdb').read_bytes()
c = CFB(db)
raw = c.read(next(e for e in c.entries if e['name']=='52'))
marker = '(* ABS_Home'.encode('utf-16le')
off = raw.index(marker)
t = raw[off:].decode('utf-16le', errors='replace')
t = t[:t.rfind(';')+1].replace('\r\n','\n')+'\n'
assert len(t.splitlines())==476 and 'AxisMax := 2;' in t
assert t.endswith('G_INPUT(RxFire, H8, RxControl, RxData[0], RxDone);\n')
s=t
def change(a,b):
    global s
    assert s.count(a)==1,(a,s.count(a))
    s=s.replace(a,b)
change('(* Offline source only: no download, RUN/STOP, force, parameter or module write. *)','(* OFFLINE DIAGNOSTIC REVIEW ONLY. Not validated for deployment. *)')
change('AbsError := 0; FaultAxis := 1; Confirm := 0;','AbsError := 0; FaultAxis := 0; Confirm := 0;')
change('AbsError := 0; SyncState := 0; SyncStep := 0; AxisIndex := 1; Confirm := 0;','AbsError := 0; FaultAxis := 0; SyncState := 0; SyncStep := 0; AxisIndex := 1; Confirm := 0;')
change('Busy := FALSE; AbsValid := FALSE; AbsFresh := FALSE; ErrorCode := 1; State := 0;','(* Retain serial ErrorCode for diagnostics until the next request. *)\n    Busy := FALSE; AbsValid := FALSE; AbsFresh := FALSE; State := 0;')
change('IF ReadTimeout THEN ReadReq := FALSE; AbsError := 902; SyncState := 90; SyncStep := 0; END_IF;','IF ReadTimeout THEN ReadReq := FALSE; AbsError := 902; FaultAxis := AxisIndex; SyncState := 90; SyncStep := 0; END_IF;')
change('IF ReadTimeout THEN ReadReq := FALSE; AbsError := 902; SyncState := 90; SyncStep := 0;','IF ReadTimeout THEN ReadReq := FALSE; AbsError := 902; FaultAxis := AxisIndex; SyncState := 90; SyncStep := 0;')
change('IF Confirm >= 3 THEN AbsError := 902; SyncState := 90; SyncStep := 0;','IF Confirm >= 3 THEN AbsError := 902; FaultAxis := AxisIndex; SyncState := 90; SyncStep := 0;')
change('IF (ErrorCode >= 8) AND (ErrorCode <= 11) THEN AbsError := 908; ELSE AbsError := 902; END_IF;\n                SyncState := 90;', 'IF (ErrorCode >= 8) AND (ErrorCode <= 11) THEN AbsError := 908; ELSE AbsError := 902; END_IF;\n                FaultAxis := AxisIndex; SyncState := 90;')
# Verify no changes to control outputs, module instructions, settings, or interlocks.
strip=lambda x:re.sub(r'\(\*.*?\*\)','',x,flags=re.S)
def match(pattern,txt):return re.findall(pattern,strip(txt),re.M)
patterns=[r'^.*\b(?:FROM|TO|G_OUTPUT|G_INPUT)\(.*$',r'^.*\b(?:b?M11[1-4]|M12[0-2])\s*:=.*$',r'^.*\b(?:awCfg\[.*?\]|AxisMax)\s*:=.*$',r'^.*(?:diQcalc :=|diPrLower|diPrUpper).*$' ,r'^.*(?:X8|X9|XA|XB|XC|XD|XE|XF|M20|M21|M1000|M105).*$']
for pat in patterns:assert match(pat,t)==match(pat,s),pat
for tok in ['IF','END_IF','CASE','END_CASE','FOR','END_FOR']:
    pat=r'\b'+tok+r'\b'
    assert len(re.findall(pat,strip(t)))==len(re.findall(pat,strip(s))),tok
for name,txt in [('ABS_Home.from_GX.st',t),('ABS_Home.GX_diagnostic_review.st',s),('GX_diagnostic.diff',''.join(difflib.unified_diff(t.splitlines(True),s.splitlines(True),fromfile='GX original',tofile='diagnostic review')))]:
    out=p/name
    assert not out.exists(),name
    out.write_text(txt,encoding='utf-8')
report='\n'.join(['PASS extraction: 476 lines from exact GX snapshot','PASS output/module instruction comparison','PASS scale, coordinate limits, existing interlock comparison','PASS ST control-block token count comparison','Not a compiler or hardware test. GX project has not been imported or modified.','Existing 904 still requires verification of actual mechanical datum, direction and limits.','GX snapshot SHA256: '+hashlib.sha256(db).hexdigest(),'Diagnostic source SHA256: '+hashlib.sha256((p/'ABS_Home.GX_diagnostic_review.st').read_bytes()).hexdigest()])
(p/'GX_diagnostic_check.txt').write_text(report+'\n',encoding='utf-8')
print(report)
