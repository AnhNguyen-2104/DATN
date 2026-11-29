from pathlib import Path
import re,hashlib,difflib
p=Path(__file__).parent
s=(p/'ABS_Home.GX_diagnostic_review.st').read_text(encoding='utf-8-sig')
original=(p/'ABS_Home.from_GX.st').read_text(encoding='utf-8-sig')
s=s.replace('40 Da.6 + Cd.3:=9003','40 Cd.9 + Cd.3:=9003',1)
s=s.replace('(* OFFLINE DIAGNOSTIC REVIEW ONLY. Not validated for deployment. *)','(* OFFLINE DIAGNOSTIC EDIT: in State 90, SyncStep 101..109 identifies source of 901. *)',1)
needle='AbsError := 901; SyncState := 90; SyncStep := 0;'
assert s.count(needle)==9
for i in range(101,110):s=s.replace(needle,f'AbsError := 901; SyncState := 90; SyncStep := {i};',1)
# In fault state the step is diagnostic only. Reset already clears it.
strip=lambda x:re.sub(r'\(\*.*?\*\)','',x,flags=re.S)
def lines(pat,t):return re.findall(pat,strip(t),re.M)
for pat in [r'^.*\b(?:FROM|TO|G_OUTPUT|G_INPUT)\(.*$',r'^.*\b(?:b?M11[1-4]|M12[0-2])\s*:=.*$',r'^.*\b(?:awCfg\[.*?\]|AxisMax)\s*:=.*$',r'^.*(?:diQcalc :=|diPrLower|diPrUpper).*$']:
    assert lines(pat,s)==lines(pat,original),pat
target=p/'ABS_Home.GX_901_diagnostic.st'
assert not target.exists()
target.write_text(s,encoding='utf-8')
(p/'GX_901_diagnostic.diff').write_text(''.join(difflib.unified_diff(original.splitlines(True),s.splitlines(True),fromfile='GX saved original',tofile='GX diagnostic')),encoding='utf-8')
for i,line in enumerate(s.splitlines(),1):
    if re.search(r'SyncStep := 10[1-9];',line):print(i,line.strip())
print('SHA256',hashlib.sha256(target.read_bytes()).hexdigest())
