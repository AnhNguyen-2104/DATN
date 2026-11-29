import subprocess, time
from pathlib import Path
base=Path(__file__).parent
edge=Path(r'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe')
assert edge.exists()
sizes=[(1550,1560),(1550,1100),(1960,1390),(1600,1100)]
for i,(w,h) in enumerate(sizes,1):
    src=base/f'DATN_PREVIEW_{i:02d}.svg'
    dst=base/f'DATN_PREVIEW_{i:02d}.png'
    cmd=[str(edge),'--headless=new','--disable-gpu','--hide-scrollbars','--no-first-run','--disable-extensions',f'--window-size={w},{h}',f'--screenshot={dst}',src.as_uri()]
    proc=subprocess.run(cmd,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=40)
    if dst.exists() and dst.stat().st_size>2000: print('PASS PNG',dst.name,dst.stat().st_size)
    else: print('FAIL PNG',i,'code=',proc.returncode,proc.stderr.decode(errors='ignore')[-350:])
