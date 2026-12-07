# SCARA HOME geometry — quy trình đo offline (2026-12-02)

Trạng thái: **CHƯA ĐO.** Đây là quy trình + biểu mẫu, không phải số liệu.
Owner xác nhận 2026-12-02: HOME chỉ `J1=J2=J3=0°`, `J4=0 mm`, cơ cấu **không
duỗi thẳng**; **không có 45°**. Góc gập, dấu nhánh, offset zero: **CHƯA XÁC MINH**.

## 1. Giới hạn bắt buộc

- Chỉ đo **tĩnh**. Không cấp điện chuyển động, không jog, không Home, không tháo
  khớp, không chỉnh QD75/PLC/GX.
- Không suy góc từ ảnh không có thước chuẩn. Ảnh chỉ dùng khi có vật chuẩn nằm
  cùng mặt phẳng và kích thước đã kiểm chứng.
- Runtime giữ disarmed. Model `Kinematics` giữ `calibrated=False` cho tới khi số
  đo được người có trách nhiệm duyệt.

## 2. Số liệu cần lấy

| Ký hiệu | Ý nghĩa | Đơn vị | Nguồn hợp lệ |
|---|---|---|---|
| `L1` | khoảng cách tâm khớp J2→J3 | mm | bản vẽ/CAD có kích thước, hoặc thước trên máy đứng yên |
| `L2` | khoảng cách tâm khớp J3→tâm tool | mm | như trên |
| `shoulder_home_deg` | góc tuyệt đối của khâu 1 trong hệ đế tại `J2=0` | deg, CCW+, trục +X của đế = 0 | bản vẽ/CAD hoặc đo góc tĩnh |
| `elbow_home_deg` | góc tương đối khâu 2 so với khâu 1 tại `J3=0` | deg | như trên |
| `elbow_sign` | nhánh động học khớp với chiều servo (`+1`/`-1`) | — | đối chiếu dấu encoder/chiều quay đã biết, không đoán |
| `tool_dx`, `tool_dy` | lệch tâm tool so với cuối khâu 2 | mm | bản vẽ/CAD hoặc đo tĩnh |
| `J1_zero_dir` | hướng trục tool tại `J1=0` so với +X của đế | deg | dấu mốc trên đế/ảnh có thước |
| `off1..off4` | offset zero từng trục (giá trị PLC) | deg / mm | đọc/đối chiếu khi có phép, không tự sửa |
| `cam_dx`, `cam_dy`, `cam_dtheta` | offset camera→base | mm / deg | hiệu chuẩn camera đã kiểm chứng |

Ghi rõ cho mỗi số: người đo, ngày, dụng cụ, sai số, ảnh/bản vẽ kèm theo.

## 3. Cách đo (chỉ tĩnh)

1. Chọn nguồn: **bản vẽ/CAD có kích thước** là ưu tiên 1; ảnh có thước chuẩn là
   ưu tiên 2; thước cơ khí trên máy đứng yên là ưu tiên 3.
2. Đánh dấu tâm khớp J2, J3 và tâm tool trên cùng mặt phẳng; đo `L1`, `L2`.
3. Tại tư thế HOME (đứng yên), đo góc khâu 1 so với +X của đế
   (`shoulder_home_deg`) và góc khâu 2 so với khâu 1 (`elbow_home_deg`).
4. Đo lệch tool (`tool_dx`, `tool_dy`) và hướng tool tại `J1=0`.
5. Chụp ảnh có thước chuẩn trong cùng mặt phẳng; lưu kèm biểu mẫu.
6. Đo lặp 2 lần độc lập; lệch quá 1° hoặc 1 mm thì đo lại/làm rõ nguồn.

## 4. Điều kiện nhập vào model

Chỉ khi có đủ `shoulder_home_deg`, `elbow_home_deg`, `elbow_sign` đã duyệt:

```python
Kinematics(shoulder_home_deg=<đo>, elbow_home_deg=<đo>,
           elbow_sign=<+1|-1>, calibrated=True)
```

Thiếu bất kỳ trường nào → giữ `calibrated=False`; model từ chối
(`E_KIN_UNCALIBRATED` / `E_HOME_GEOMETRY_UNSET`). **Không** đặt
`calibrated=True` từ ước lượng, ảnh không scale, hay giá trị mặc định.

## 5. Bằng chứng cần lưu

- Bản vẽ/CAD (trích vùng kích thước) hoặc ảnh có thước chuẩn.
- Biểu mẫu §2 đã điền, có người đo/ngày/dụng cụ/sai số.
- Ảnh tư thế HOME đứng yên, thấy rõ mốc J2/J3/tool.
- Kết luận: số nào đã kiểm chứng, số nào còn thiếu.

## 6. Ngoài phạm vi

- Mọi lệnh chuyển động, Home, jog, servo enable, ghi QD75/PLC, GX download.
- Suy góc từ ảnh không có thước; dùng 45° hoặc bất kỳ góc đoán nào.
