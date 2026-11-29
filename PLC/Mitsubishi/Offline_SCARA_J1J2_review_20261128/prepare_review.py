from pathlib import Path
import hashlib, re, difflib
p=Path(__file__).parent
raw=(p/'ABS_Home.original.st').read_bytes()
src=raw.decode('utf-8-sig')
nl='\r\n' if '\r\n' in src else '\n'
s=src.replace('\r\n','\n')
def replace(a,b,n=1):
    global s
    assert s.count(a)==n,(a,s.count(a),n)
    s=s.replace(a,b)
replace('(*       40 Da.6 + Cd.3:=9003','(*       40 Cd.9 + Cd.3:=9003')
replace('(* Offline source only: no download, RUN/STOP, force, parameter or module write. *)','(* OFFLINE REVIEW CANDIDATE ONLY; diagnostics changes, NOT approved for live deployment. *)')
replace('AbsError := 0; FaultAxis := 1; Confirm := 0;','AbsError := 0; FaultAxis := 0; Confirm := 0;')
replace('AbsError := 0; SyncState := 0; SyncStep := 0; AxisIndex := 1; Confirm := 0;','AbsError := 0; FaultAxis := 0; SyncState := 0; SyncStep := 0; AxisIndex := 1; Confirm := 0;')
replace('    FOR iAxis := 1 TO 4 DO bAxisFresh[iAxis] := FALSE; END_FOR;\n    Busy := FALSE; State := 0; Attempt := 0; ErrorCode := 0;','    Position1 := 0; Position2 := 0; Position3 := 0; Position4 := 0;\n    FOR iAxis := 1 TO 4 DO\n        bAxisFresh[iAxis] := FALSE; diAbsPulse[iAxis] := 0; diQ[iAxis] := 0;\n    END_FOR;\n    Busy := FALSE; State := 0; Attempt := 0; ErrorCode := 0; LastError := 0;\n    ReadSuccess := FALSE; ServoAlarm := FALSE;')
replace('Busy := FALSE; AbsValid := FALSE; AbsFresh := FALSE; ErrorCode := 1; State := 0;','(* Preserve the last serial diagnostic until a new request/reset. *)\n    Busy := FALSE; AbsValid := FALSE; AbsFresh := FALSE; State := 0;')
replace('IF ReadTimeout THEN ReadReq := FALSE; AbsError := 902; SyncState := 90; SyncStep := 0; END_IF;','IF ReadTimeout THEN ReadReq := FALSE; AbsError := 902; FaultAxis := AxisIndex; SyncState := 90; SyncStep := 0; END_IF;')
replace('IF ReadTimeout THEN ReadReq := FALSE; AbsError := 902; SyncState := 90; SyncStep := 0;','IF ReadTimeout THEN ReadReq := FALSE; AbsError := 902; FaultAxis := AxisIndex; SyncState := 90; SyncStep := 0;')
replace('IF Confirm >= 3 THEN AbsError := 902; SyncState := 90; SyncStep := 0;','IF Confirm >= 3 THEN AbsError := 902; FaultAxis := AxisIndex; SyncState := 90; SyncStep := 0;')
replace('IF (ErrorCode >= 8) AND (ErrorCode <= 11) THEN AbsError := 908; ELSE AbsError := 902; END_IF;\n                SyncState := 90;', 'IF (ErrorCode >= 8) AND (ErrorCode <= 11) THEN AbsError := 908; ELSE AbsError := 902; END_IF;\n                FaultAxis := AxisIndex; SyncState := 90;')
# No changes to motion, limits, scaling, or communications outputs.
original=src.replace('\r\n','\n')
for pattern in [r'^.*\b(?:FROM|TO|G_OUTPUT|G_INPUT)\(.*$',r'^.*\b(?:M111|M112|M113|M114) := .*$',r'^.*\b(?:bM111|bM112|bM113|bM114) := .*$',r'^.*(?:diQcalc :=|diPrLower|diPrUpper|awCfg\[0\] :=|awCfg\[24\] :=).*$']:
    assert re.findall(pattern,original,re.M)==re.findall(pattern,s,re.M),pattern
target=p/'ABS_Home.review_only.st'
assert not target.exists()
target.write_bytes(s.replace('\n',nl).encode('utf-8-sig' if raw.startswith(b'\xef\xbb\xbf') else 'utf-8'))
(p/'review.diff').write_text(''.join(difflib.unified_diff(original.splitlines(True),s.splitlines(True),fromfile='original',tofile='review_only')),encoding='utf-8')
# Mathematical model only; no PLC or GX calls.
def decode_hex(h):
    n=int(h,16)
    return n-(1<<32) if n&(1<<31) else n
def model(pulse, scale, lower=0, upper=27000000):
    q=pulse*scale
    return q, 0 if lower<=q<=upper else 904
cases=[('J1 zero',0,30,0,0),('J2 zero',0,36,0,0),('J1 previous negative',-3309,30,-99270,904),('J2 previous positive',13649,36,491364,0),('J1 upper boundary',900000,30,27000000,0),('J1 above boundary',900001,30,27000030,904),('J2 negative',-1,36,-36,904)]
report=['OFFLINE ONLY: numerical model, not GX compile or PLC hardware test.']
for name,pulse,scale,expected,err in cases:
    assert decode_hex(f'{pulse&0xffffffff:08X}')==pulse
    assert model(pulse,scale)==(expected,err)
    report.append(f'PASS {name}: pulse={pulse} q={expected} error={err}')
for h,n in [('FFFFFFFF',-1),('80000000',-2147483648),('7FFFFFFF',2147483647),('00000000',0)]:
    assert decode_hex(h)==n
    report.append(f'PASS signed hex {h}: {n}')
report+=['PASS static output/limit lines unchanged from external 479-line source','GX compile: NOT RUN','PLC write: NOT RUN','Actual geometry/axis direction and scale: NOT VERIFIED','Existing external source interlock changes vs GX require commissioning review','Original SHA256: '+hashlib.sha256(raw).hexdigest(),'Candidate SHA256: '+hashlib.sha256(target.read_bytes()).hexdigest()]
(p/'offline_test.txt').write_text('\n'.join(report)+'\n',encoding='utf-8')
print('\n'.join(report))
