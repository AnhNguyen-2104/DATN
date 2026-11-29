# ABS Home — Checklist chạy lại lần đầu sau sự cố 904 (2026-11-29)

Tài liệu vận hành, chỉ đọc và ghi biên bản. **Không thực thi** trong phiên soạn thảo này.

## 0. Cảnh báo bắt buộc

- **Servo OFF**, mọi chuyển động bị inhibit trong toàn bộ checklist. Không jog servo, không lệnh chuyển động qua PLC, không enable servo, không nhả phanh trừ khi theo đúng hướng dẫn nhà sản xuất và có người có thẩm quyền đứng máy.
- Vùng làm việc an toàn: không người, không dụng cụ trong vùng nguy hiểm; đã xác nhận E-stop và rào chắn.
- Chỉ người có thẩm quyền vận hành (Master-DATN / chủ máy / người được uỷ quyền) mới được thực hiện. Tài liệu này **KHÔNG thay thế** quy trình an toàn tại máy, LOTO và quy trình vận hành nội bộ.
- Phạm vi tài liệu: đọc/ghi nhận bằng chứng, quyết định phương án. **Không** ghi ADS/MC, không download/activate PLC, không Run/Stop CPU, không ghi tham số QD75/MR-J4, không thay đổi E-stop/IO.
- Mọi giá trị "hiện tại" dưới đây lấy từ bằng chứng ngày 2026-11-28; **không** phải giá trị live của lần chạy lại. Giá trị live phải đọc lại và ghi vào biên bản.

## 1. Cổng xác định build (bắt buộc trước mọi kết luận)

Không kết luận PASS/FAIL và không chọn ngưỡng raw trước khi hoàn tất mục này.

**Trạng thái hiện tại: PLC đang chạy bản nào — CHƯA XÁC MINH.** Không kết luận build, không chọn ngưỡng raw cho tới khi có ảnh Verify `MAIN1`. Delta theo commit: xem `Docs/ABS_HOME_SOURCE_VS_TEST_20261129.md` mục A.0 (`d0c5616` 2026-11-28 21:34:45 thêm bản 483 dòng với J2 zero=−1/deadband/AxisMax; `00a980e` 21:42:44 đổi `ErrorCode` idle). Không tự đồng bộ hai bản.

1. Trong GX Works2, online với `Q06UDEH` (`192.168.3.40`), mở `MAIN1 > ABS_Home`, dùng chức năng **Verify** với project đang mở và lưu ảnh màn hình kết quả (Match/không Match, danh sách khác biệt).
2. Đối chiếu với **hai** nguồn lưu trữ:
   - **As-built (bản ghi nhận đã nạp ngày 28/11; danh tính với CPU CHƯA XÁC MINH):** `PLC/Mitsubishi/Offline_SCARA_J1J2_review_20261128/ABS_Home.from_GX.st`, 476 dòng, md5 `dce4e7805ddd34da21be212af5f62f52`. Bản này không có trong lịch sử commit nhánh này.
   - **Repo (nguồn hiện hành, sửa SAU deploy):** `PLC/Mitsubishi/ABS_Home.st`, 486 dòng, md5 `e24cb3c87738ca8c5003c89796c20eaf`; commit `d0c5616` + `00a980e` (2026-11-28 21:34/21:42).
3. Ghi rõ trong biên bản: **"Build đang chạy = as-built"** hoặc **"= repo"** hoặc **"khác cả hai"**. Nếu khác cả hai: **DỪNG**, không chạy tiếp, báo chủ máy.

Bốn khác biệt quyết định kết quả (đã đối chiếu `diff`):

| # | Hạng mục | As-built (476 dòng) | Repo (486 dòng) | Ảnh hưởng tới lần chạy lại |
|---:|---|---|---|---|
| 1 | J2 `ZeroPulse` | `0` — chỉ `awCfg[24]=2; [25]=1; [38]=36; [40]=1` (`ABS_Home.from_GX.st:31`) | `-1` (`HFFFF`) — thêm `awCfg[34]:=-1; [35]:=-1` (`ABS_Home.st:31-32`) | `diQ[2] = raw×36` (as-built) vs `(raw+1)×36` (repo). Cùng raw `+13649` cho `491.364` vs `491.400` |
| 2 | Deadband ±10 pulse | Không có (`ABS_Home.from_GX.st:163-164`) | Có; `diDelta` trong `[-10,+10]` bị đặt 0 (`ABS_Home.st:166-168`) | Quyết định ngưỡng raw hợp lệ của J1 (mục 3) |
| 3 | Gating `XA`/`XB` theo `AxisMax` | Kiểm `NOT XA AND NOT XB` vô điều kiện (`ABS_Home.from_GX.st:102,206,223,239,254`) | Bỏ qua `XA`/`XB` khi `AxisMax=2` (`ABS_Home.st:103-106,211,229,246,261`) | As-built: `XA=1` ⇒ **901**. Repo: `XA` bị bỏ qua |
| 4 | `ErrorCode` khi idle | `ErrorCode := 1` (`ABS_Home.from_GX.st:318`) | `ErrorCode := 0` (`ABS_Home.st:327-328`) | Chỉ ảnh hưởng cách đọc Watch, **không** phải fault; không dùng `ErrorCode` làm tiêu chí PASS |

> [SUY LUẬN] Repo là bản sửa sau sự cố, chưa từng nạp: số liệu sự cố 904 khớp as-built (zero=0, không deadband): J1 `-3309×30 = -99.270`, J2 `13649×36 = 491.364`. Nếu là repo, J2 phải ra `491.400`. Cần xác nhận bằng Verify tại mục 1, không dựa vào suy luận này.

## 2. Điều kiện tiên quyết

| Hạng mục | Điều kiện bắt buộc | Căn cứ / ghi chú |
|---|---|---|
| An toàn | Servo OFF; motion inhibited; vùng an toàn; người có thẩm quyền | Mục 0 |
| Đường đọc ABS | Cáp USB **CN5 (MR Configurator2) đã rút** khỏi đường đọc CN3/CH2 | Tránh xung đột cổng; chụp ảnh xác nhận |
| Interlock | `M20=0`, `M21=0`, `M1000=0`, `M105=0`, và phải giữ OFF suốt chu kỳ | `ABS_Home.st:106`, `:211-212`, `:246`, `:261` |
| Reset | **Không** giữ `M131=1`; chỉ một xung cạnh lên khi `M122=0` và không Busy | `ABS_Home.st:37-47` |
| Permissive | `X0=1`, `Y0=1` | `ABS_Home.st:103` |
| | **Cảnh báo:** `DEPLOY_STATUS` ghi `X0` OFF và `Y0` OFF ngày 25/11 (`Docs/ABS_HOME_DEPLOY_STATUS_20261125.md:92,96`) → **phải xác nhận lại live**; nếu còn OFF, chu kỳ không qua state 10 | Ảnh monitor `X0`,`Y0` có timestamp |
| QD75 lỗi trục 1–2 | `X8=0`, `X9=0` | `ABS_Home.st:104`; cả hai build đều kiểm |
| QD75 `XA`/`XB` | Nếu build = **as-built**: **bắt buộc `XA=0`, `XB=0`**, nếu `XA=1` (ví dụ lỗi axis 3 mã 102) ⇒ **901**. Nếu build = **repo**: `XA`/`XB` được bỏ qua khi `AxisMax=2` | `ABS_Home.from_GX.st:102` vs `ABS_Home.st:103-106`; `Docs/ABS_HOME_COMPACT_20261127.md` mục "Liên động QD75 theo AxisMax" |
| Busy | `XC..XF=0` | `ABS_Home.st:104-105,211-212` |
| Không tác động | Không tác động `M111..M114` (output nội bộ của state 40) | `ABS_Home.st:239-241,309-312` |
| Watch table | Đủ label: `SyncState`, `SyncStep`, `AbsError`, `AxisIndex`, `Position1`, `Position2`, `diAbsPulse[1..2]`, `diQ[1..2]`, `bAxisFresh[1..2]`, `PositionValid1..4`, `M120`, `M121`, `M122`, `M111..M114`, `X0`, `Y0`, `X8..XF` | `Docs/ABS_HOME_TEST_PROCEDURE_20261128.md:61-85` |
| Mảng trong GX | Kiểm GX monitor được phần tử mảng (`diAbsPulse[1]`, `diQ[1]`, `bAxisFresh[1]`...). Nếu không, dùng `Position1`/`Position2` làm bằng chứng ABS (gán cùng nguồn) | `ABS_Home.st:130-134` |
| Chu kỳ first-scan | Chờ first-scan ổn định (state 0→10, timer 3,5 s) trước khi pulse `M131`; không pulse khi chu kỳ đang chạy | `ABS_Home.st:12-14`, `:66-68` |

## 3. Phương án 1 — dịch J1 về miền raw hợp lệ

Không sửa tham số. Chỉ dịch cơ khí J1 khi servo OFF bằng tay (nhả phanh theo hướng dẫn nhà sản xuất), **không** dùng jog servo/PLC, **không** dùng PLC để set origin.

### 3.1. Ngưỡng chính xác (phụ thuộc build — xem mục 1)

J1: `ScaleNum=30`, `ScaleDen=1`, `1 unit = 1e-5 deg` ⇒ `1 pulse = 30×1e-5 = 0,0003°`.

| Build | Điều kiện raw J1 để không 904 | `diQ[1]` tương ứng | Ghi chú |
|---|---|---|---|
| Repo (có deadband) | `raw ≥ -10` pulse (và thực tế nên `raw ≥ 0`) | `diQ=0` khi `raw∈[-10,+10]` | `-10` pulse tương đương `-0,003°` |
| As-built (không deadband) | `raw ≥ 0` pulse | `diQ=raw×30 ≥ 0` | `raw=-1..-10` vẫn cho `diQ` âm ⇒ 904 |

> [SUY LUẬN] Ghi chú làm việc ghi "`-10` pulse ≈ `-0,0003°`" là **sai hệ số 10**; tính đúng: `10 × 0,0003° = 0,003°`. Trên thực tế nên đưa J1 về `raw ∈ [0, +10]` để an toàn cho cả hai build.

Hiện trạng 28/11 (bằng chứng live, không phải giá trị lần chạy lại):
- J1 raw `-3309` pulse ≈ `-0,9927°`; `diQ = -99.270` (`-3309×30`), nhỏ hơn `Pr.13 = 0` ⇒ 904 tại `ABS_Home.st:191-194`.
- Cần dịch **tối thiểu `+3299` pulse** để chạm `raw=-10` (chỉ đủ cho repo). Khuyến nghị dịch **`+3310…+3320` pulse ≈ `+0,993…+0,996°`** để về `raw≈+1…+11`.
- J2 raw `+13649` ≈ `+4,91°`; kỳ vọng `diQ[2]=491.364` (as-built) hoặc `491.400` (repo). Kiểm cả J2 dù không dịch.

### 3.2. Trình tự

| Bước | Thao tác | Kỳ vọng / bằng chứng |
|---:|---|---|
| 1 | Ghi baseline: `Position1`/`diAbsPulse[1]`, `diQ[1]`, `U0\G800/801`, trạng thái `SyncState/AbsError` (nếu đang 90/904) | Ảnh + bảng số có người ký |
| 2 | Servo OFF. Nhả phanh J1 theo hướng dẫn nhà sản xuất, dịch trục bằng tay theo chiều làm raw tăng (xác định chiều bằng quan sát raw ở bước 4), khoảng `+1°` | Nhật ký thao tác tay, không có lệnh servo/PLC |
| 3 | Khoá phanh, xác nhận servo vẫn OFF, interlock mục 2 còn đúng | Ảnh |
| 4 | Pulse `M131` **đúng một lần** (ON rồi OFF), chờ chu kỳ kết thúc | Ảnh M131 ON/OFF; `M122=0` sau đó |
| 5 | Đọc lại raw và `diQ`: yêu cầu `raw ≥ 0` (as-built) hoặc `raw ≥ -10` (repo); `diQ[1] ∈ [0, Pr.12]`; `S32(G800,G801)=diQ[1]` | Ảnh watch table + phép tính tay |
| 6 | Kiểm J2: `diQ[2]` đúng công thức build; vẫn trong `[0, Pr.12]` | Ảnh + phép tính |
| 7 | Kết thúc: `SyncState=50`, `SyncStep=0`, `AbsError=0`, `M120=1`, `M121=0`, `M122=0`, `PositionValid1/2=1`, `bAxisFresh1/2=1` | Ảnh cuối + bảng PASS |

### 3.3. Rủi ro phương án 1

- Datum cơ khí có thể đang sai; dịch `~1°` chỉ làm số liệu lọt dải, **không** sửa datum.
- Thay đổi pose cơ khí J1 ảnh hưởng frame vision; phải thông báo chủ sở hữu frame (Master-DATN/App/Vision) và chạy lại acceptance vision nếu cần.
- Cần người có thẩm quyền xác nhận hướng và lượng dịch; ghi lại chiều quay thực tế.
- Không dùng PLC/Md.20/ZeroPulse để "set origin" — đó là che lỗi, không phải hiệu chuẩn.

## 4. Phương án 2 — quyết định Pr.13 (gói quyết định, KHÔNG thực thi)

Đây là gói quyết định. Không có bước nào trong mục này được thực hiện trong tài liệu này.

**Đầu vào bắt buộc trước khi quyết định:**

| # | Đầu vào | Chủ sở hữu / nguồn |
|---:|---|---|
| 1 | Dải cơ khí thật J1/J2 (theo bản vẽ, có giới hạn cơ khí và khoảng an toàn) | Thiết kế cơ khí / bản vẽ |
| 2 | Định nghĩa datum (gốc 0° nằm ở đâu, theo chiều nào) | Thiết kế / Master-DATN |
| 3 | Chủ sở hữu frame vision và ảnh hưởng khi đổi giới hạn | Master-DATN/App/Vision |

**Giá trị ứng viên:** `Pr.13 = -1.800.000` (`-18°`) hoặc đối xứng `Pr.13 = -27.000.000` (`-270°`, nếu `Pr.12=27.000.000`).

**Tiền kiểm:**
1. Đọc live `Pr.12`/`Pr.13` cả hai trục: J1 `G18..G21`, J2 `G168..G171` (`ABS_Home.st:182-190`).
2. Giải quyết mâu thuẫn `Pr.12`: `26.672.320` (`0x0196FCC0`) trong `Docs/ABS_HOME_DEPLOY_STATUS_20261125.md:80-81` so với `27.000.000` (`0x019BFCC0`) trong `Docs/ABS_HOME_2AXIS_SCOPE_20261128.md` bảng sự cố. **CHƯA XÁC MINH** giá trị đúng; nếu `Pr.12=26.672.320` thì phương án đối xứng phải là `-26.672.320`, không phải `-27.000.000`.
3. Backup tham số QD75 (toàn bộ buffer liên quan) và ghi hash file backup trước khi ghi.
4. Phê duyệt rõ ràng bằng văn bản của người có thẩm quyền, nêu đúng trục, địa chỉ, giá trị cũ/mới.

**Trình tự (ngoài PLC, thủ công, có bốn mắt):** ghi `Pr.13` bằng công cụ cấu hình QD75 → đọc lại verify → chạy lại chu kỳ `M131` → kiểm `diQ` vẫn trong dải và Md.20 verify → lưu biên bản.

**Rollback:** khôi phục `Pr.13` cũ từ backup, verify lại, chạy lại chu kỳ.

**Rủi ro còn lại:** che lỗi datum không lặp lại; lệch toạ độ vision; phải chạy lại acceptance toàn bộ; giá trị sai có thể cho phép preset ngoài dải cơ khí thật.

## 5. So sánh hai phương án và khuyến nghị

| Tiêu chí | Phương án 1 (dịch J1) | Phương án 2 (sửa Pr.13) |
|---|---|---|
| Thay đổi tham số | Không | Có, ghi QD75 |
| Sửa được nguyên nhân gốc (datum) | Không | Không |
| Ảnh hưởng vision/frame | Có (pose đổi ~1°) | Có (dải toạ độ đổi) |
| Thời gian / rủi ro | Thấp, nhanh | Trung bình, cần phê duyệt + backup |
| Điều kiện tiên quyết | Servo OFF, dịch tay, xác nhận hướng | Dải cơ khí thật + datum + chủ frame vision |

**Khuyến nghị:** ưu tiên **phương án 1** nếu dịch `~1°` là pose chấp nhận được và datum đã được xác nhận lại. Chỉ chọn **phương án 2** sau khi xác nhận dải cơ khí thật và giải quyết mâu thuẫn `Pr.12`. **Không phương án nào sửa được datum không lặp lại** — nếu raw J1 tiếp tục trôi khỏi dải sau khi chạy lại, phải dừng và xử lý gốc cơ khí/encoder, không nới giới hạn thêm.

## 6. Danh sách ảnh chụp / biên bản bắt buộc (1–12)

| # | Ảnh / biên bản | Phải thấy rõ |
|---:|---|---|
| 1 | An toàn | Servo OFF (đèn/trạng thái), motion inhibited, vùng an toàn, cáp **CN5 đã rút**, timestamp |
| 2 | Watch table trước | `SyncState`, `AbsError`, `M120/M121/M122`, `X0`, `Y0`, `X8..XF`, `M20/M21/M1000/M105` trước khi pulse |
| 3 | `Pr.12`/`Pr.13` J1 | `G18`,`G19`,`G20`,`G21`; ghi rõ giá trị 32-bit |
| 4 | `Pr.12`/`Pr.13` J2 | `G168`,`G169`,`G170`,`G171` |
| 5 | `Md.20` | `G800/801` (J1) và `G900/901` (J2) trước khi chạy |
| 6 | Raw + `diQ` trước | `Position1`/`diAbsPulse[1]`, `diQ[1]`; `Position2`/`diAbsPulse[2]`, `diQ[2]`; ghi rõ đang monitor mảng hay dùng `Position1/2` |
| 7 | Xung `M131` | Ảnh/log ON rồi OFF **một lần**, thời điểm |
| 8 | Trạng thái sau | `SyncState=50`, `SyncStep=0`, `AbsError=0`, `M120=1`, `M121=0`, `M122=0`, `PositionValid1=1`, `PositionValid2=1`, `bAxisFresh1=1`, `bAxisFresh2=1`, `M111..M114=0` |
| 9 | Bảng tính tay `diQ` vs raw | J1: `diQ[1]=raw×30`. J2: `(raw+1)×36` nếu zero=-1, hoặc `raw×36` nếu as-built. Kèm `S32(G800,G801)=diQ[1]`, `S32(G900,G901)=diQ[2]` |
| 10 | Verify `MAIN1` | Màn hình GX Verify kết quả Match/không Match với project; kèm kết luận build (mục 1) |
| 11 | Nếu phương án 2 | `Pr.13` trước/sau, verify readback, hash file backup tham số |
| 12 | Nếu fault test | Ảnh interlock bị làm false (an toàn, đã phê duyệt) và trạng thái `M121=1`, `M120=0`; ghi rõ không chuyển động, không alarm thật |

Bổ sung bắt buộc trong biên bản: bảng build (mục 1), bảng điều kiện tiên quyết (mục 2) có chữ ký, và bảng PASS/FAIL (mục 7).

## 7. Bảng PASS/FAIL cho lần chạy lại

Không chép nguyên bảng của quy trình 28/11; các dòng dưới đây đã sửa theo zero/deadband/build.

| Tiêu chí | PASS (as-built) | PASS (repo) | FAIL |
|---|---|---|---|
| Build | Verify khớp `dce4e78…` (476 dòng) | Verify khớp `e24cb3c8…` (486 dòng) | Không xác định / khác cả hai: dừng |
| An toàn | Servo OFF, motion inhibited suốt quá trình | Như as-built | Có chuyển động/servo ON: dừng |
| `XA`/`XB` | **Bắt buộc `=0`** trước khi chạy | Được bỏ qua khi `AxisMax=2`; ghi nhận giá trị | As-built mà `XA=1` ⇒ 901 |
| Raw J1 | `raw ≥ 0` | `raw ≥ -10` (nên `≥0`) | Nhỏ hơn ngưỡng tương ứng build |
| `diQ[1]` | `= raw×30`, trong `[0, Pr.12]` | `= raw×30` (deadband đưa `[-10,10]` về 0), trong `[0, Pr.12]` | Ngoài dải hoặc sai đẳng thức |
| `diQ[2]` | `= raw×36` | `= (raw+1)×36` | Sai công thức build hoặc ngoài dải |
| Md.20 | `S32(G800,G801)=diQ[1]`; `S32(G900,G901)=diQ[2]` | Như as-built | Lệch |
| Chu kỳ | `SyncState=50`, `SyncStep=0`, `AbsError=0` | Như as-built | Khác |
| Cờ | `M120=1`, `M121=0`, `M122=0`, `M111..M114=0`, `PositionValid1/2=1`, `bAxisFresh1/2=1` | Như as-built | Khác |
| `ErrorCode` idle | Có thể `1`; **không** dùng làm tiêu chí | Kỳ vọng `0`; **không** dùng làm tiêu chí | Chỉ dùng `AbsError` để kết luận fault |
| Fault fail-closed (nếu test) | Interlock false ⇒ `M121=1`, `M120=0`, không chuyển động | Như as-built | Không fault, có chuyển động/alarm thật |

Ghi chú: `Pr.12` phải đọc live; chưa chốt `26.672.320` hay `27.000.000` (mục 4). Mọi so sánh dải dùng giá trị live đã chụp ở mục 6.

## 8. Câu hỏi mở cho Master-DATN / chủ máy

1. Build nào đang thực sự chạy trên `MAIN1` sau ngày 28/11 — as-built, repo, hay bản khác? Ai xác nhận?
2. Datum J1/J2 đã được xác nhận lại sau sự cố chưa; ai là chủ sở hữu datum?
3. Dải cơ khí thật của J1/J2 theo bản vẽ là bao nhiêu; có cho phép dịch J1 `~1°` không?
4. `Pr.12` đúng là `26.672.320` hay `27.000.000`; ai chịu trách nhiệm chốt giá trị?
5. Frame vision hiện do Master-DATN/App/Vision quản lý ở đâu; dịch J1 `~1°` hoặc đổi `Pr.13` có cần chạy lại acceptance vision không?
6. Ai phê duyệt và ai thực hiện ghi `Pr.13` nếu chọn phương án 2; backup tham số QD75 được lưu ở đâu?
7. Có cần giữ nguyên pose cơ khí cho mục đích khác (an toàn, va chạm, giới hạn cơ khí) trước khi dịch J1 không?

## Nguồn đối chiếu

| Tệp | Số dòng | md5 |
|---|---:|---|
| `PLC/Mitsubishi/ABS_Home.st` (repo) | 486 | `e24cb3c87738ca8c5003c89796c20eaf` |
| `PLC/Mitsubishi/Offline_SCARA_J1J2_review_20261128/ABS_Home.from_GX.st` (as-built) | 476 | `dce4e7805ddd34da21be212af5f62f52` |
| `Docs/ABS_HOME_TEST_PROCEDURE_20261128.md` | 133 | — |
| `Docs/ABS_HOME_2AXIS_SCOPE_20261128.md` | 93 | — |
| `Docs/ABS_HOME_COMPACT_20261127.md` | 130 | — |
| `Docs/ABS_HOME_DEPLOY_STATUS_20261125.md` | 147 (working tree; 145 tại commit) | `b97ac71485a26b343a9f332aff8a633e` |

Dẫn chứng chính: `ABS_Home.st:32` (J2 zero), `:166-168` (deadband), `:103-106,211-212,229-230,246,261` (gating `XA/XB`), `:191-194` (kiểm `Pr.12/Pr.13`), `:182-190` (đọc `Pr.12/Pr.13`), `:221-222` (ghi `wBfm+6` = `Cd.9`), `:327-328` (idle `ErrorCode`), `:37-47` (`M131`); `ABS_Home.from_GX.st:30-31` (J2 zero), `:102-104,206,223,239,254` (kiểm `XA/XB` vô điều kiện), `:163-164` (không deadband), `:318` (idle `ErrorCode=1`); `Docs/ABS_RS422_TEST_STATION1_20261121.md:593` (`9003` dùng `Cd.9` tại 1506/1606/1706/1806) và `:645` (`X10..X13` = start complete).

Lưu ý thuật ngữ: các tài liệu cũ gọi lệnh ghi `wBfm+6` (`G1506` cho J1) là "Da.6", nhưng với start `No.9003` địa chỉ đó là **`Cd.9`** (target current value); `Da.6` là `G2006/G8006`. Đây là lỗi đặt tên trong tài liệu, không phải lỗi chương trình (`ABS_Home.st:221-222`; `Docs/ABS_RS422_TEST_STATION1_20261121.md:592-593`).

Các mục chưa xác minh trong tài liệu này: giá trị `Pr.12` live, trạng thái `X0/Y0` live, build đang chạy, chiều/dung sai dịch J1 thực tế, và mọi giá trị "trước/sau" của lần chạy lại — đều đánh dấu **CHƯA XÁC MINH** cho tới khi có ảnh/biên bản tương ứng.
