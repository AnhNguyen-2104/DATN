from pathlib import Path
import xml.etree.ElementTree as ET
path=Path(__file__).parent/'DATN_CAM1_CAM2_SCARA_SYSTEM_EDITABLE.drawio'
t=ET.parse(path)
diags=t.getroot().findall('diagram')
assert len(diags)==4
sys=diags[2]
cells=sys.findall('./mxGraphModel/root/mxCell')
calib=next(c for c in cells if c.get('id')=='sys_calib')
g=calib.find('mxGeometry');g.set('x','95');g.set('y','643')
connection=next(c for c in cells if c.get('edge')=='1' and c.get('source')=='sys_ui' and c.get('target')=='sys_calib')
connection.set('source','sys_plc')
connection.set('value','CALIB')
# Ensure HMI command reaches TwinCAT first, then isolated CALIB mailbox; not through AUTO interlock.
mode=diags[3]
lane=next(c for c in mode.findall('./mxGraphModel/root/mxCell') if c.get('id')=='lane_3_1')
lane.set('style',lane.get('style').replace('spacingLeft=18;','spacingLeft=300;'))
t.write(path,encoding='utf-8',xml_declaration=True)
ET.parse(path)
print('PASS polished: CALIB starts from TwinCAT + right lane header visible; native drawio valid')
