# ABS Home — Brief quyết định lần chạy lại đầu tiên sau lỗi 904 (2026-11-29)

Tài liệu quyết định, **chỉ đọc**. Không thực thi, không ghi tham số, không lệnh PLC/GX/MC trong phiên soạn. Mọi giá trị "live" phải đọc lại và ghi biên bản có timestamp/ảnh.

## 0. Quyết định đã chốt (2026-11-29)

Chủ đã chốt mặc định; ghi lại để mọi lần chạy lại dùng cùng một căn cứ:

- **Hướng xử lý 904: PA1** — dịch J1 vật lý tới ≥ datum rồi pulse `M131` đúng một lần; **không đổi tham số**. PA2 (`Pr.13`) chỉ xét sau khi đo dải cơ khí thật.
- **`Pr.12`/`Pr.13` phải đo lại trên PLC trước mọi lần restore**; không dùng `26.672.320` hay `27.000.000` cũ làm chuẩn.
- **Frame vision** khi đổi pose/giới hạn: master + bot WPF giữ; phải thông báo trước khi dịch J1.
- Không thực thi PLC/GX trong tài liệu này; các mục 1–7 dưới là phân tích hỗ trợ, không thay đổi quyết định trên.

## 1. Tóm tắt

- 904 ngày 28/11 do J1 `diQ = -99.270` < `Pr.13 = 0` (`ABS_Home.st:193`; `Docs/ABS_HOME_2AXIS_SCOPE_20261128.md:70,72`).
- Danh tính build đang chạy trên CPU: **CHƯA XÁC MINH** (chưa có ảnh Verify `MAIN1`).
- Cả hai nguồn đều không tự "cứu" raw `-3309`: as-built không deadband → `-3309×30 = -99.270`; repo có deadband ±10 nhưng J1 `ZeroPulse=0` nên `diDelta = -3309` vẫn ngoài dải → `-99.270` (không đổi).
- Vì vậy phải chọn: dịch cơ khí J1 (PA1) hoặc nới `Pr.13` (PA2). Brief này không thực hiện phương án nào.

## 2. Sự kiện đã đo (nguồn)

| Sự kiện | Giá trị | Nguồn |
|---|---|---|
| J1 raw | `-3309` pulse → `diQ -99.270` (as-built `raw×30`) | `Docs/ABS_HOME_2AXIS_SCOPE_20261128.md:72`; so sánh `ABS_Home.st:193` |
| J2 raw | `+13649` pulse → `491.364` (as-built `raw×36`) / `491.400` (repo `(raw+1)×36`) | `...2AXIS_SCOPE...:73`; `Docs/ABS_HOME_904_RERUN_CHECKLIST_20261129.md:29` |
| `Pr.13` J1 | `0` (G20/G21) | `...2AXIS_SCOPE...:70` |
| `Pr.12` J1 | `26.672.320` (`0x0196FCC0`) **hoặc** `27.000.000` (`0x019BFCC0`) — **CHƯA XÁC MINH** | `Docs/ABS_HOME_DEPLOY_STATUS_20261125.md:80-81` vs `...2AXIS_SCOPE...:69` |

## 3. Phương án 1 — dịch J1 (và kiểm J2) về miền hợp lệ

Không sửa tham số. Chỉ dịch cơ khí J1 khi **servo OFF**, bằng tay, theo hướng dẫn nhà sản xuất; không jog servo/PLC.

**Ngưỡng raw J1 để không 904 (phụ thuộc build):**

| Build | Điều kiện raw J1 | `diQ[1]` tại home | Ghi chú |
|---|---|---|---|
| Repo (deadband ±10) | `raw ≥ -10` | `0` khi `raw∈[-10,+10]` | `-10` pulse = `-0,003°` |
| As-built (không deadband) | `raw ≥ 0` | `raw×30` | `raw=-1..-10` vẫn âm → 904 |

**Lượng dịch từ raw hiện tại `-3309`** (1 pulse J1 = `30×1e-5 = 0,0003°`):

| Đích | Δpulse | Δđộ | Ghi chú |
|---|---:|---:|---|
| `raw = -10` | `+3299` | `+0,9897°` | tối thiểu cho repo |
| `raw = 0` | `+3309` | `+0,9927°` | tối thiểu cho as-built |
| `raw = +10..+100` (khuyến nghị) | `+3319..+3409` | `+0,9957..+1,0227°` | an toàn cho cả hai build [SUY LUẬN] |

**J2:** nếu as-built và `raw = -1` thì `diQ = -36 < 0` → cũng 904; phải đưa `raw ≥ 0`. Raw sự cố `+13649 ≈ +4,9136°` nằm trong `[0, Pr.12]` nhưng lệch ~4,9° so với datum hiệu chuẩn — là đầu vào quyết định, **phải đo live**.

**Trình tự 5 bước:**
1. Ghi baseline: `Position1`/`diAbsPulse[1]`, `diQ[1]`, `Position2`/`diAbsPulse[2]`, `diQ[2]`, `U0\G800/801`, `U0\G900/901`, `SyncState/AbsError` (ảnh + chữ ký).
2. Servo OFF; nhả phanh J1 theo hướng dẫn; dịch tay theo chiều làm raw **tăng** khoảng `+1°` (xác định chiều bằng quan sát raw).
3. Khoá phanh; xác nhận servo vẫn OFF và interlock mục 6 còn đúng.
4. Pulse `M131` **đúng một lần** (ON→OFF) khi `M122=0`, không Busy; chờ chu kỳ xong.
5. Đọc lại raw + `diQ`: yêu cầu `raw ≥ 0` (as-built) hoặc `≥ -10` (repo); `diQ[1] ∈ [0, Pr.12]`; phép tính tay khớp; kết thúc `SyncState=50`, `AbsError=0`.

**Rủi ro PA1:** có thể datum cơ khí đang sai — dịch ~1° chỉ làm số liệu lọt dải, **không sửa datum**; thay đổi pose J1 ảnh hưởng frame vision (phải thông báo chủ sở hữu frame và chạy lại acceptance vision); cần người có thẩm quyền xác nhận hướng/lượng dịch.

## 4. Phương án 2 — đổi `Pr.13`

Gói quyết định, **không thực thi** ở đây. Chỉ xét sau khi có dải cơ khí thật và phê duyệt bằng văn bản.

| Ứng viên `Pr.13` | Giá trị (unit `1e-5°`) | Ghi chú |
|---|---:|---|
| `-18,00000°` | `-1.800.000` | ứng viên nghiệp vụ |
| Đối xứng nếu `Pr.12 = 27.000.000` | `-27.000.000` | phụ thuộc `Pr.12` live |
| Đối xứng nếu `Pr.12 = 26.672.320` | `-26.672.320` | phụ thuộc `Pr.12` live |
| Tối thiểu để nhận J1 đo được | `≤ -99.270` (ví dụ `-100.000 = -1,0°`) | sát ngưỡng, ít dư an toàn |

**Rủi ro PA2:** che lỗi datum (sự cố có thể lặp ở vị trí khác); đổi cửa sổ toạ độ vision; cần ghi tham số QD75 + verify + backup/rollback; cần phê duyệt dải cơ khí thật. Không thay thế hiệu chuẩn.

## 5. So sánh

| Tiêu chí | PA1 — dịch J1 | PA2 — đổi `Pr.13` |
|---|---|---|
| Ghi tham số | Không | Có (QD75 `Pr.13`, cần backup) |
| Sửa datum gốc | Không (chỉ dịch pose) | Không (che lỗi) |
| Ảnh hưởng vision | Có (~1° pose) | Có (đổi cửa sổ toạ độ) |
| Phê duyệt cần | Người vận hành + chủ frame vision | Dải cơ khí + 4 mắt + văn bản |
| Rủi ro chính | Datum vẫn sai; lệch pose | Cho phép vượt dải cơ khí; lặp lỗi |

**Khuyến nghị:** ưu tiên **PA1** nếu chấp nhận pose lệch ~1° và datum được xác nhận lại; chỉ cân nhắc **PA2** sau khi đã xác nhận dải cơ khí thật và đọc live `Pr.12`/`Pr.13`.

## 6. Cần đo/xác nhận trên PLC trước khi chọn

Tất cả dòng dưới **CHƯA XÁC MINH** cho tới khi chụp ảnh/ghi timestamp.

| Giá trị | Địa chỉ / cách đọc | Vì sao |
|---|---|---|
| Build `MAIN1` | GX Verify; so md5 `e24cb3c8…` (repo) / `dce4e78…` (as-built) | Quyết định ngưỡng raw và công thức J2 |
| `Pr.12`/`Pr.13` J1 | `U0\G18..G21` | Chặn 904; giải mâu thuẫn `Pr.12` |
| `Pr.12`/`Pr.13` J2 | `U0\G168..G171` | Kiểm J2 có thể 904 |
| `X0`, `Y0` | Monitor | Permissive state 10; DEPLOY 25/11 ghi OFF (`...DEPLOY_STATUS...:92,96`) |
| `X8`, `X9` | Monitor | Lỗi trục 1–2 |
| `XA`, `XB` | Monitor | As-built kiểm vô điều kiện → 901 nếu ON |
| `Cd.19` | `U0\G1521` / `U0\G1621` | Nếu `=1`, start bị inhibit → 905 |
| `Position1`/`Position2` (hoặc `diAbsPulse[1..2]`) | Watch table | Nguồn raw thực tế |
| `Md.20` | `U0\G800/801` (J1), `U0\G900/901` (J2) | Đối chiếu `diQ` đã ghi |
| Datum cơ khí J1/J2 | Quan sát/đo cơ khí có người chứng kiến | Xác nhận ~4,9° lệch là thật hay sai số |

## 7. Ghi chú nguồn

Không có giá trị nào trong tài liệu này được đo trong phiên soạn; mọi số suy ra từ `-3309`/`13649` được đánh dấu **[SUY LUẬN]**.
