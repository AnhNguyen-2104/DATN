# CP3 — source-level device xref + reach/catch simulation (2026-12-02)

Trạng thái: offline, chưa chạm GX. **Không thay GX xref.**

## 1. Source-level device xref (chỉ file có text)

Công cụ: `Tools/scara/device_xref.py` (bỏ comment `(* *)` và `//`, nhận `D/M/X/Y/W/R/T/C` + hex).
Phạm vi: `E:\Orca\DATN\PLC\Mitsubishi` — 51 file `.st/.csv/.txt`. Log đầy đủ: `03_source_device_xref.log`; JSON: `03_source_device_xref.json`.

| Vùng đề xuất | Kết quả trong source | Ý nghĩa |
|---|---|---|
| `D4000..D4023` | **không có** reference | chưa dùng trong source text |
| `D4030..D4036` | **không có** | chưa dùng |
| `M500..M511` | **không có** | chưa dùng |
| `M120..M123` | **đang dùng** (ABS_Home, Tracking_4V_QD62, Track_Encoder, ABS_QD75_Restore + backups) | xác nhận xung đột GANTRY; không dùng |
| `M129..M131` | **đang dùng** (M129/M130 trong ABS_QD75_Restore; M131 trong ABS_Home) | không dùng cho CP2 |

Tổng: 198 token, 778 reference.

**Giới hạn bắt buộc ghi rõ:** `MAIN`, `MAIN1`, `POU_01` chỉ tồn tại trong GX project (`projectdatalist.xml`), **không có source text** trong repo → chúng **không** được quét. Vì vậy "không có reference" ở trên KHÔNG chứng minh vùng trống trong project GX. GX cross-reference vẫn cần thiết và vẫn đang bị chặn (desktop khoá).

## 2. Mô phỏng reach/catch (04_reach_sim.log) — đã sửa 2026-12-02

Công cụ: `Tools/scara/reach_sim.py`.

**Thu hồi:** các số reach cũ (2/2209 và kịch bản `j3+180` = 1703/2209) dựa trên
giả định elbow-up + offset đoán, và một lần hiểu nhầm "HOME bent 45°". Chủ xác
nhận 2026-12-02: **không có 45°**; HOME chỉ `J1=J2=J3=0°`, `J4=0 mm`, cơ cấu
không duỗi thẳng. Góc gập/zero-offset thực **CHƯA XÁC MINH**. Các số cũ bị xoá,
không thay bằng góc đoán khác.

- Mặc định: model từ chối (`E_KIN_UNCALIBRATED`) → log **không có số reach**.
- `--fixture`: chỉ để kiểm tra toán, dùng góc **TUỲ Ý** (shoulder=-90, elbow=+45,
  sign=+1), **KHÔNG phải hình học máy**; log ghi rõ nhãn này.
- Kết luận giữ nguyên: quy ước zero/dấu J2/J3 **CHƯA XÁC MINH**; không thể chốt
  "0..270 hợp lệ" cho tới khi đo.
- Catch window (quãng vật đi trong lúc phản ứng): 50 mm/s × 50/100/200 ms =
  2,5/5/10 mm; 200 mm/s × 200 ms = 40 mm. Chỉ là bảng mô phỏng; `mmPerCount`,
  tốc độ băng, latency thật **chưa đo**.
- Per-axis speed: 90 °/s trên trục 2 bị từ chối với limit 60 °/s → hàm chặn hoạt
  động; limit thật **chưa có**.

## 3. Hợp đồng khởi động G1 (J3/J4 + ABS) — đề xuất, chưa code

- `ABS_Home.st:13` `AxisMax := 2` → phải `4`; config `awCfg[48..71]` (J3) và `[72..95]` (J4) hiện bằng 0.
- J3: mode 2 (rotary no-wrap), station 2, scale theo Pr (deg), ZeroPulse/HomeValue **chưa đo**.
- J4: mode 1 (linear), station 3, scale mm→0.1 µm, ZeroPulse/HomeValue **chưa đo**.
- Thứ tự khởi động đề xuất: đọc ABS 4 trục (2 mẫu bằng nhau) → convert + kiểm Pr.12/13 từng trục → preset Md.20 4 trục → verify → `SyncState=50`; fail-closed nếu bất kỳ trục lỗi.
- Chưa sửa `ABS_Home.st`: thay đổi này ảnh hưởng POU đang chạy và cần GX Rebuild + readback (đang bị chặn).

## 4. Nguyên mẫu POU ST

**Chưa tạo.** Lý do: G1 (config J3/J4) và G2 (CPU/904) chưa xác minh, device map chưa có GX xref, quy ước khớp chưa đo. Viết POU lúc này sẽ phải viết lại và có nguy cơ bị dùng nhầm. Model + test offline (CP1d) là mức an toàn tối đa hiện tại.

## 5. Unknown còn lại
- Mixed-unit degree+mm trong 4-axis interpolation: manual chỉ nêu rõ mm+inch; degree+mm **CHƯA XÁC MINH**.
- Pr.1/2/3/4, Pr.8, Pr.12/13/14 live readback: chưa có.
- Device map thật: chờ GX xref.
- G1 `AxisMax=2`; G2 CPU/904: vẫn mở.
