# ABS_Home — Đối chiếu nguồn repo với bản đã nạp và sai lệch tài liệu (2026-11-29)

## 0. Mục đích, phạm vi, nguồn đối chiếu

**Mục đích.** Chốt bằng chứng cho một câu hỏi duy nhất: tài liệu kiểm thử hiện có đang mô tả **nguồn repo 486 dòng** hay **bản 476 dòng được ghi nhận là đã nạp xuống CPU Q06UDEH ngày 2026-11-28**, và những sai lệch nào khiến một lần chạy lại có thể kết luận sai. Tài liệu này là đầu vào cho quyết định chạy lại, không phải biên bản nghiệm thu.

**Phạm vi.** Chỉ đọc và đối chiếu tệp trong repo. Không thực hiện bất kỳ thao tác nào lên PLC/GX Works2/MR Configurator2/ADS: không ghi BFM, không download/activate, không Run/Stop, không lệnh chuyển động, không đổi E-stop/IO, không ghi tham số QD75/MR-J4. Không có readback live nào trong phiên này; mọi kết luận phụ thuộc CPU đều được đánh dấu `CHƯA XÁC MINH` hoặc `[SUY LUẬN]`.

### Nguồn đối chiếu

| Tệp | Vai trò | Dòng | MD5 | Git (commit cuối chạm tệp) |
|---|---|---:|---|---|
| `PLC/Mitsubishi/ABS_Home.st` | Nguồn repo hiện tại | 486 | `e24cb3c87738ca8c5003c89796c20eaf` | `00a980e` 2026-11-28 |
| `PLC/Mitsubishi/Offline_SCARA_J1J2_review_20261128/ABS_Home.from_GX.st` | Bản đọc ngược từ GX (thư mục review 2026-11-28); danh tính với CPU: `CHƯA XÁC MINH` | 476 | `dce4e7805ddd34da21be212af5f62f52` | `dbb49ca` 2026-11-29 (đưa vào git) |
| `Docs/ABS_HOME_TEST_PROCEDURE_20261128.md` | Quy trình kiểm thử | 133 | `10acf850fcce27d33007b26b1d3cce0b` | `dbb49ca` 2026-11-29 |
| `Docs/ABS_HOME_2AXIS_SCOPE_20261128.md` | Phạm vi 2 trục + sự cố 904 | 93 | `fcd85410651f70634a69ed0d7e5b0a2a` | `d0c5616` 2026-11-28 |
| `Docs/ABS_HOME_COMPACT_20261127.md` | Mô tả compact + trạng thái triển khai | 130 | `cb04e340ecb47010c71c2d1d75554134` | `00a980e` 2026-11-28 |
| `Docs/ABS_HOME_DEPLOY_STATUS_20261125.md` | Trạng thái triển khai 2026-11-25 | 147 | `b97ac71485a26b343a9f332aff8a633e` | `dbb49ca` 2026-11-29 |
| `Docs/ABS_RS422_TEST_STATION1_20261121.md` | Bản đồ địa chỉ QD75 (Cd.9/Da.6) | 781 | `f05a3d63f5b6e9349260d2e934e8806e` | `dbb49ca` 2026-11-29 |

Ghi chú định danh build: commit cuối cùng chạm `ABS_Home.st` là `00a980e` ("keep idle ABS engine ErrorCode at zero", 2026-11-28 21:42 +0700); commit trước đó là `d0c5616` ("restore two-axis ABS positions at startup", 2026-11-28 21:31 +0700). HEAD của repo tại thời điểm đối chiếu là `3bc135c` (2026-11-29), nhưng hai commit sau chỉ thêm tài liệu/CSV, không chạm `ABS_Home.st`.

MD5 và số dòng của `ABS_HOME_DEPLOY_STATUS_20261125.md` là **bản working tree hiện tại**, đã có 2 dòng ghi chú migration chưa commit; bản tại commit `dbb49ca` ngắn hơn đúng 2 dòng và không có ghi chú đó.

---

## A. As-built PLC vs repo source

Hai bản chỉ khác nhau **bốn nhóm logic** (diff `from_GX` → repo); phần còn lại trùng từng dòng. Tổng chênh lệch là +10 dòng, phân bố không đều (xem B.1), nên không thể dịch số dòng bằng một offset cố định.

### A.0. Delta theo commit và định danh build

**PLC đang chạy bản nào: CHƯA XÁC MINH.** Phiên này chỉ đọc tệp, không có readback `MAIN1`. Không tự đồng bộ hai bản.

| Commit | Thời điểm (+0700) | Nội dung | Dòng trong repo hiện tại |
|---|---|---|---|
| `d0c5616` | 2026-11-28 21:34:45 | Thêm `ABS_Home.st` 483 dòng (bulk add; git không tách được từng hunk). Bản này đã chứa cả ba nhóm logic: J2 `ZeroPulse=-1`; deadband ±10; interlock `AxisMax` | `:31-32`; `:165-168`; `:103-106,211-212,229-230,246,261` |
| `00a980e` | 2026-11-28 21:42:44 | +3 dòng comment và đổi `ErrorCode` idle `1→0` | `:324-326`; `:328` |

Bản 476 dòng `dce4e78…` **không có** trong lịch sử commit của nhánh này; nó chỉ tồn tại ở thư mục `Offline_SCARA_J1J2_review_20261128/` và được đưa vào git ở `dbb49ca` (2026-11-29). Hai commit sửa nguồn có thời gian soạn 21:31–21:42 ngày 28/11, tức **sau** lần ghi MAIN1 đã ghi nhận, nhưng phiên này không có bằng chứng đã nạp lại. Vì vậy repo là "bản sửa sau deploy", không được gọi là "bản đang chạy".

| # | Hạng mục | Repo source (486 dòng) | As-built from_GX (476 dòng) | Hệ quả |
|---|---|---|---|---|
| A1 | J2 `ZeroPulse` | `ABS_Home.st:31-32`: comment "ZeroPulse -1"; `awCfg[34] := -1; awCfg[35] := -1;` → `D3034/D3035 = HFFFF/HFFFF` (DINT −1) | `from_GX:30-31`: comment "ZeroPulse 0"; dòng ghi không có `awCfg[34]/[35]`, nên vòng xóa `from_GX:27` để chúng bằng 0 | Repo dịch gốc J2 thêm 1 pulse; as-built không dịch. Mọi tài liệu nói "J2 ZeroPulse = −1" chỉ đúng với repo. |
| A2 | Deadband ±10 pulse | `ABS_Home.st:8` (comment) và `ABS_Home.st:165-168`: `diDelta := diAbsPulse - diZero`; nếu `diDelta` trong `[-10,+10]` thì `diDelta := 0` | `from_GX:163-164`: `diDelta := diAbsPulse - diZero` rồi kiểm dấu ngay, **không có** clamp | Repo kẹp jitter quanh datum; as-built thì không. Tài liệu nói "deadband ±10" chỉ đúng với repo. |
| A3 | Interlock QD75 theo `AxisMax` | `ABS_Home.st:103-106` (state 10), `:211-212` (state 40 bước 1), `:229-230` (bước 6), `:246` (bước 2), `:261` (bước 3): `XA/XB/XE/XF` chỉ tham gia khi `AxisMax >= 3/4` | `from_GX:102-103` (state 10), `:206` (bước 1), `:223` (bước 6), `:239` (bước 2), `:254` (bước 3): kiểm `X8 OR X9 OR XA OR XB ... XF` **vô điều kiện** | Với `AxisMax=2`, repo bỏ qua `XA/XB/XE/XF`; as-built vẫn bắt buộc tất cả bằng 0. Tài liệu nói "bỏ qua XA/XB" chỉ đúng với repo. |
| A4 | `ErrorCode` khi engine idle | `ABS_Home.st:324-328`: comment giải thích; `ErrorCode := 0` | `from_GX:317-318`: `ErrorCode := 1` | Watch trên as-built thấy `ErrorCode=1` khi idle; trên repo thấy 0. Không ảnh hưởng `AbsError`/chu kỳ. |

### Hệ quả và bằng chứng 904

Tài liệu mô tả J2 `ZeroPulse=-1`, deadband ±10 hoặc "XA/XB bị bỏ qua" đang mô tả **nguồn repo**, không mô tả **build đang chạy trên CPU**. Bằng chứng số học từ sự cố 904 ngày 2026-11-28:

| Trục | Raw ABS (2AXIS_SCOPE:72-73) | Tính theo as-built (zero=0, không deadband) | Tính theo repo (J2 zero=−1, deadband ±10) | Khớp |
|---|---:|---|---|---|
| J1 | `-3309` | `-3309 × 30 = -99,270` | `(-3309 − 0) × 30 = -99,270` (ngoài deadband) | Cả hai |
| J2 | `13649` | `13649 × 36 = 491,364` | `(13649 − (−1)) × 36 = 491,400` | **Chỉ as-built** |

Giá trị live ghi trong `ABS_HOME_2AXIS_SCOPE_20261128.md:72-73` là `-99,270` và `491,364`. Số J2 khớp phép nhân với zero=0 và **lệch đúng 36 đơn vị** so với zero=−1. `[SUY LUẬN]` Vì không có readback live trong phiên này, đây là suy luận từ số đo đã ghi, không phải bằng chứng đọc trực tiếp CPU: CPU đã chạy bản as-built (zero=0), không chạy repo.

Điểm quan trọng cho lần chạy lại: deadband **không** sửa được 904. J1 có `diDelta = -3309`, nằm ngoài `[-10,+10]`, nên dù chạy repo thì `diQ` vẫn là `-99,270` và vẫn `< Pr.13 = 0` tại `ABS_Home.st:193` (as-built: `from_GX:188-189`). J1 phải dịch vật lý tới raw ≥ −10 pulse (repo) hoặc ≥ 0 (as-built) trước khi chạy lại.

---

## B. Sai lệch tài liệu vs thực tế

Mức: **Cao** = có thể dẫn tới kết luận PASS/FAIL sai hoặc preset sai; **Trung bình** = gây hiểu nhầm vận hành, có thể phát hiện khi đối chiếu; **Thấp** = chỉ ảnh hưởng dẫn chứng.

Lưu ý số dòng `DEPLOY_STATUS`: tệp hiện có thêm 2 dòng ghi chú migration ở đầu (dòng 2-3), nên mọi trích dẫn của bản gốc 2026-11-25 đã tăng +2. Bảng dưới dùng **số dòng hiện tại**; trong ngoặc là số dòng bản gốc khi khác.

| ID | Tài liệu:dòng | Tài liệu nói | Thực tế (source:dòng, as-built:dòng) | Tác động | Mức |
|---|---|---|---|---|---|
| D1 | `TEST_PROCEDURE:9,44,59`; `COMPACT:27-32` (bảng dòng 32) | First scan chỉ ghi offset `0/1/14/16` (J1) và `24/25/38/40` (J2); `D3034..D3037` dự kiến 0; bảng COMPACT ghi J2 `ZeroPulse=0` | Repo `:32` ghi thêm `awCfg[34]=-1`, `awCfg[35]=-1` → `D3034/D3035=HFFFF`; as-built `:31` không ghi → 0 | Nếu dùng bảng COMPACT/TEST_PROCEDURE làm tiêu chí cho repo, `D3034/D3035` sẽ FAIL; nếu áp cho as-built thì đúng. Hai build có datum J2 khác nhau 1 pulse. | Cao |
| D2 | `TEST_PROCEDURE:73-74,98-99,111,127-128`; `2AXIS_SCOPE:34` | `diQ[2] = Position2 × 36` (bỏ qua zero và deadband) | Repo `:154-155` dựng `diZero` từ `awCfg[34/35] = -1`; `:165` `diDelta = raw − diZero`; `:166-168` kẹp `ABS(diDelta) ≤ 10` về 0; `:173` nhân 36; `:196` gán `diQ`. As-built `:163,168,191`: `diQ = raw × 36` | Tiêu chí PASS "×36" sai với repo: đúng phải là `(raw+1)×36`, và tại home `raw=-1` cho `diQ=0` chứ không phải `-36`. Với as-built, home `raw=-1` cho `diQ=-36`, không phải 0. | Cao |
| D3 | `TEST_PROCEDURE:22`; `2AXIS_SCOPE:14-15` | Bắt buộc `X8..XF=0`; chương trình "bỏ qua" `XA/XB/XE/XF` khi `AxisMax=2` | Repo `:103-106,211-212,229-230,246,261` gate theo `AxisMax`; as-built `:102-103,206,223,239,254` đòi tất cả `X8..XF=0` | Câu "bỏ qua XA/XB" sai với PLC đang chạy: nếu `XA/XB=1`, as-built vào 901, repo chạy tiếp. Câu "X8..XF=0" sai với repo. Đây là điều kiện tiên quyết trực tiếp của lần chạy lại. | Cao |
| D4 | Nhiều dòng, xem B.1 | Trích dẫn số dòng của bản as-built 476 dòng | Repo 486 dòng, +10 dòng phân bố không đều; một số ref còn không khớp cả as-built | Đọc sai nhánh code khi đối chiếu; ví dụ `:189` là điều kiện giới hạn dưới, nay ở `:193`. | Trung bình |
| D5 | `COMPACT:22,58`; `TEST_PROCEDURE:34`; `DEPLOY_STATUS:40` (gốc 38) | Gọi vùng đích preset là **Da.6**; `DEPLOY_STATUS:40` ghi công thức `wBfm := 2000 + 6000*(n-1) + 6` | Repo `:221-223` ghi `wBfm+6`/`wBfm+7` với `wBfm=1500+100*(n-1)` → `G1506/1507` (J1), `G1606/1607` (J2); với start 9003 đây là **Cd.9** (`ABS_RS422_TEST_STATION1_20261121.md:593`). Da.6 là `G2006/G8006` (`...:585-592`). `DEPLOY_STATUS:40` mô tả bản 1975 dòng tiền refactor, không phải compact. | Người vận hành có thể monitor/ghi nhầm `G2006` thay vì `G1506`; hiểu sai vùng đích của preset. | Trung bình |
| D6 | `COMPACT:129`; `COMPACT:32` | Nguồn compact `476` dòng, MD5 `aaf668d3998f495fa214f2e93af0756f`; J2 `ZeroPulse=0` | Repo `486` dòng, MD5 `e24cb3c87738ca8c5003c89796c20eaf`; sau bản deploy 2 commit (`d0c5616`, `00a980e`); J2 zero=−1 tại `:32` | Tài liệu định danh sai build đang được mô tả; đây là gốc của D1/D2. | Cao |
| D7 | `DEPLOY_STATUS:80-81` (gốc 78-79) vs `2AXIS_SCOPE:69,71` | Pr.12 J1/J2 = `26,672,320` (`0x0196FCC0`) vs `27,000,000` (`0x019BFCC0`) | Cả hai mã hex tự nhất quán: `0x0196FCC0 = 406×65536 + 64,704 = 26,672,320`; `0x019BFCC0 = 411×65536 + 64,704 = 27,000,000`. Chênh `327,680` đơn vị = `3.27680°`. Không có readback live trong phiên này. | Dải cho phép và quyết định 904 phụ thuộc Pr.12/Pr.13; không thể chốt nếu chưa đọc lại. | Cao (`CHƯA XÁC MINH`) |
| D8 | Không có tệp bằng chứng; kỳ vọng tại `ABS_HOME_LOGIC_ALIGN_20261127.md:66-72` | Bàn giao cho rằng acceptance đã PASS (`SyncState=50`, `AbsError=0`) | Không có tệp runtime nào trong `Docs/` ghi nhận PASS. `COMPACT:130` nói runtime "**chưa được kiểm thử/giám sát**"; `2AXIS_SCOPE:55-63` ghi dừng tại state 30 với `AbsError=904`; `LOGIC_ALIGN:66-72` chỉ là bảng kỳ vọng sau deploy | Nếu coi acceptance đã đạt, sẽ bỏ qua 904 và bỏ qua việc J1 ngoài dải. | Cao (`CHƯA XÁC MINH` cho phía handoff) |
| D9 | `TEST_PROCEDURE:15-24` (điều kiện tiên quyết), `:107-115` (các bước) | Không có bước đọc/kiểm `Cd.19` trước khi bật `M111..M114` | Repo không đọc `Cd.19`: không có `1521`, `1621`, `+21` trong `ABS_Home.st` (grep 0 match). `Cd.19` = BFM `1500+100*(n-1)+21` = `1521/1621` (`DEPLOY_STATUS:41`, gốc 39). Nếu `Cd.19=1`, start bị inhibit và state 40 hết 2 s → 905 (`ABS_Home.st:254-258`) | Có thể fail 905 dù mọi thứ khác đúng; quy trình hiện không phủ trường hợp này. | Trung bình (`[SUY LUẬN]` về hành vi QD75, `CHƯA XÁC MINH`) |
| D10 | `2AXIS_SCOPE:39,44` vs `:73` | J2 raw tại home hiệu chuẩn = `-1`; tại 904 raw = `+13649` | Nếu cùng datum, J2 đã dịch `13650` pulse ≈ `4.91°` (`13649 / 2778 ≈ 4.913°`, theo `2AXIS_SCOPE:46,73`) | Chạy lại sẽ preset `Md.20` theo raw hiện tại. Nếu datum cơ khí đã đổi, Md.20 sai ~4.9°; cần quyết định jog về home hay chấp nhận datum mới. Đây là đầu vào quyết định, không phải lỗi nguồn. | Cao |

### B.1. Ánh xạ dòng cũ → dòng hiện tại (D4)

Chênh lệch +10 dòng đến từ: +1 comment deadband (`ABS_Home.st:8`), +1 ở interlock state 10, +3 deadband (`:166-168`), +2 ở hai nhánh state 40 (bước 1 và bước 6), +3 comment idle (`:324-326`). Offset tăng dần: +1 ở đầu tệp, +2 sau interlock state 10, +5 sau deadband, +6 sau nhánh bước 1, +7 sau nhánh bước 6, +10 sau comment idle.

| Trích dẫn trong tài liệu | Ý nghĩa | Dòng as-built | Dòng repo hiện tại |
|---|---|---:|---:|
| `AxisMax` tại `:12` | `AxisMax := 2` | 12 | **13** |
| `:27-31` | Xóa `awCfg` + 4 offset cấu hình mỗi trục | 27-31 | **28-32** (toàn khối init `diQ/diAbsPulse` là 25-32) |
| `:128` | Gán `diAbsPulse[]`/`bAxisFresh[]`, `Position1..4` | 128 | **130-134** |
| `:189` | Điều kiện giới hạn dưới (`diQcalc < diPrLower`) | 188-189 | **193** |
| `:191` | Gán `diQ[CfgIdx]` | 191 | **196** |
| `:77` | `M120 := (SyncState = 50)` | 77 | **78** |
| `:289-290` | Nhãn state 50 và tắt `M111..M114` | 289-290 | **296-297** (state 50 kết thúc ở 298) |
| `:265-286` | Verify `Md.20` trong state 40 | 264-275 | **271-282** |
| `:168-172` | Nhân scale `diTmp2 := (diDelta*ScaleNum)/ScaleDen` | 165-168 | **170-173** |
| `:152-159` | Dựng số 32-bit có dấu | 152-159 | **154-161** |
| `:173-176` | `MOD 36000000` khi Mode=0 | 173-175 | **175-178** |
| `:102-106` | Interlock state 10 | 102-104 | **103-106** |
| `:206-207` | Interlock state 40 bước 1 (điều kiện + nhánh lỗi) | 206-207 | **211-213** |

Ghi chú: `:265-286` không khớp cả as-built (264-275). Đây không chỉ là drift +10 mà là trích dẫn chép từ bản trước deploy; cần đọc lại theo repo khi đối chiếu.

---

## C. Kết luận

1. **Tin được (đã đối chiếu tệp).** Repo và as-built chỉ khác bốn nhóm logic A1-A4; phần còn lại trùng. Cả hai bản chỉ đọc ABS và ghi preset BFM, không ra lệnh chuyển động, không ghi tham số QD75/MR-J4 (`ABS_Home.st:1-3,9`; `from_GX:1-8`). Nguyên nhân 904 là kiểm giới hạn dưới (`ABS_Home.st:193`; `from_GX:188-189`) với `diQ = -99,270 < Pr.13 = 0`, và deadband ±10 không cứu được giá trị `-3309`.
2. **Suy luận mạnh — CHƯA XÁC MINH live.** Số đo 904 (`J2 = 13649 → 491,364`) khớp as-built zero=0 và lệch 36 so với repo zero=−1. Đây là suy luận từ số đo đã ghi, không phải đọc trực tiếp CPU. **PLC đang chạy bản nào: CHƯA XÁC MINH.** Tài liệu mô tả J2 zero=−1/deadband/XA-XB bị bỏ qua đang mô tả repo, không mô tả build đã nạp.
3. **`CHƯA XÁC MINH`.** (a) Danh tính build đang chạy: `from_GX` là readback cũ, chưa đọc lại MAIN1 trong phiên này. (b) Pr.12/Pr.13 live: hai tài liệu ghi hai giá trị khác nhau (D7). (c) `Cd.19` live tại `G1521/G1621` và hành vi inhibit start. (d) Trạng thái `XA/XB` live. (e) Datum cơ khí hiện tại của J2 (D10). (f) Mọi tuyên bố acceptance đã PASS: không có tệp bằng chứng.
4. **Phải giải quyết trước khi chạy lại.**
   1. Chốt build: Verify/readback `MAIN1` và so với một trong hai MD5 (`e24cb3c8…` repo hoặc `dce4e78…` as-built). Quyết định chạy bản nào là quyết định riêng, không tự động.
   2. Đọc live Pr.12/Pr.13 J1/J2 (`G18/G19`, `G20/G21`, `G168/G169`, `G170/G171`) và chốt một giá trị; không dùng D7 làm căn cứ.
   3. Đọc live `Cd.19` (`G1521/G1621`) trước khi pulse `M131`; nếu khác 0, xử lý theo tài liệu QD75 trước khi start.
   4. Chốt datum J2: jog J2 về raw ≈ −1 (nếu muốn giữ datum 2026-11-28) hay chấp nhận raw hiện tại và ghi nhận Md.20 dịch ~4.9°.
   5. Đọc live `XA/XB`: nếu as-built đang chạy, chúng phải 0; nếu chạy repo, được phép 1 theo `AxisMax=2`. Không trộn tiêu chí của hai bản.
   6. J1 phải về raw ≥ −10 pulse (repo, nhờ deadband) hoặc ≥ 0 (as-built) trước khi chạy lại; nếu không, 904 sẽ lặp lại.
   7. Không dùng `TEST_PROCEDURE`/`COMPACT` làm tiêu chí J2 zero/deadband cho as-built; nếu chạy repo, cập nhật tiêu chí thành `(raw+1)×36` và `D3034/D3035=HFFFF`.

---

### Nguồn đối chiếu (tóm tắt)

- `PLC/Mitsubishi/ABS_Home.st` — 486 dòng, MD5 `e24cb3c87738ca8c5003c89796c20eaf`, commit `00a980e`.
- `PLC/Mitsubishi/Offline_SCARA_J1J2_review_20261128/ABS_Home.from_GX.st` — 476 dòng, MD5 `dce4e7805ddd34da21be212af5f62f52`.
- `Docs/ABS_HOME_TEST_PROCEDURE_20261128.md` — 133 dòng, MD5 `10acf850fcce27d33007b26b1d3cce0b`.
- `Docs/ABS_HOME_2AXIS_SCOPE_20261128.md` — 93 dòng, MD5 `fcd85410651f70634a69ed0d7e5b0a2a`.
- `Docs/ABS_HOME_COMPACT_20261127.md` — 130 dòng, MD5 `cb04e340ecb47010c71c2d1d75554134`.
- `Docs/ABS_HOME_DEPLOY_STATUS_20261125.md` — 147 dòng, MD5 `b97ac71485a26b343a9f332aff8a633e`.
- `Docs/ABS_RS422_TEST_STATION1_20261121.md` — 781 dòng, MD5 `f05a3d63f5b6e9349260d2e934e8806e`.
