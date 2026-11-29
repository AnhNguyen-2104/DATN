from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import xml.etree.ElementTree as ET
folder=Path(__file__).parent
file=folder/'DATN_CAM1_CAM2_SCARA_SYSTEM_EDITABLE.drawio'
root=ET.parse(file).getroot()
assert len(root.findall('diagram'))==4
names=['DATN_CAM1_CAM2_SCARA_SYSTEM_EDITABLE.drawio','CHECKPOINT.md']+[f'DATN_PREVIEW_{i:02d}.{ext}' for i in range(1,5) for ext in ('svg','png')]
zpath=folder/'DATN_DRAWIO_CAMERAS_SCARA_FLOWCHARTS.zip'
with ZipFile(zpath,'w',compression=ZIP_DEFLATED) as z:
    for n in names:
        p=folder/n
        if not p.exists() or not p.stat().st_size: raise FileNotFoundError(p)
        z.write(p,arcname=n)
with ZipFile(zpath) as z:
    assert len(z.namelist())==len(names)
    assert z.testzip() is None
print('PASS DRAWIO native',file.stat().st_size,'bytes')
print('PASS ZIP',zpath.stat().st_size,'bytes',len(names),'files')
print('PATH',zpath)
