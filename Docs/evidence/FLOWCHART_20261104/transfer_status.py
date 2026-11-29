from pathlib import Path
import zlib, base64
p=Path(__file__).with_name('DATN_CAM1_CAM2_SCARA_SYSTEM_EDITABLE.drawio')
data=p.read_bytes()
enc=base64.b64encode(zlib.compress(data,9)).decode()
print(enc)
