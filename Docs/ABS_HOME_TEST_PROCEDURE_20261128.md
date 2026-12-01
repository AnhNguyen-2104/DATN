# Quy trình kiểm thử ABS Home — Q06UDEH (2026-11-28)

> **BẮT BUỘC (2026-12-01, QA Check):** phần thân dưới đây dùng số dòng/công thức của **as-built 476**. Nguồn hiện hành là `PLC/Mitsubishi/ABS_Home.st` 486 dòng (md5 `e24cb3c8`); chỉ dùng quy trình này khi đã đọc **errata ở cuối tài liệu** cùng `Docs/ABS_HOME_SOURCE_VS_TEST_20261129.md`.

## 0. Phạm vi và cảnh báo bắt buộc

- Đích đã triển khai: Q06UDEH, `192.168.3.40`. Tài liệu này chỉ mô tả quan sát device/local label và phép thử commissioning có kiểm soát; không cho phép chuyển động, tạo alarm thật, sửa chương trình/tham số hay nạp lại PLC.
- **Servo phải OFF và mọi chuyển động phải bị inhibit trong toàn bộ phép thử.** Nguồn compact chỉ đọc ABS và preset Md.20, không thực hiện home/origin hay lệnh chuyển động (`ABS_Home.st:1-5`).
- **PLC đã có cơ hội chạy một chu kỳ ngay khi vào RUN:** nhánh khởi tạo chạy khi `SM402 OR NOT bInit`, đặt `bAutoStart=TRUE`, rồi state 0 tự sang state 10 (`ABS_Home.st:11-14`, `ABS_Home.st:80-84`). Điều đó không chứng minh chu kỳ đã thành công.
- **Md.20 chỉ được coi là preset đúng giá trị tính toán khi đã xác nhận state 50 qua `M120=1`.** Chương trình chỉ sang state 50 sau khi cả hai trục đã preset và verify Md.20 (`ABS_Home.st:265-286`); chỉ state 50 mới bật `M120` (`ABS_Home.st:77`, `ABS_Home.st:289-290`).
- **First scan xóa toàn bộ `D3000..D3095` rồi chỉ ghi lại các offset cấu hình** `0/1/14/16` cho J1 và `24/25/38/40` cho J2 (`ABS_Home.st:27-31`). Mọi word khác trong khối — kể cả `D3018/19` và `D3042/43` — **không nhận mẫu ABS**; mẫu ABS chỉ nằm ở local `diAbsPulse[]` (`ABS_Home.st:128`). Vì vậy không được dùng `D3018/19` hay `D3042/43` làm bằng chứng ABS.

> **Yêu cầu bắt buộc về local label:** phép đối chiếu toán học phải dùng local label (`SyncState`, `SyncStep`, `AbsError`, `AxisIndex`, `Position1`, `Position2`, `diAbsPulse[1..2]`, `diQ[1..2]`, `bAxisFresh[1..2]`, `PositionValid1..4`). Các label này do GX auto-assign; phải xác nhận GX Works2 đang monitor được chúng trong POU `ABS_Home` trước khi ký nghiệm thu. **Nếu GX không monitor được phần tử mảng** (`diAbsPulse[1]`, `diQ[1]`, `bAxisFresh[1]`…), dùng `Position1`/`Position2` làm bằng chứng ABS: hai biến này được gán bằng `AbsPosition` cùng lúc với `diAbsPulse` (`ABS_Home.st:128-132`).

## 1. Điều kiện tiên quyết

| Hạng mục | Điều kiện bắt buộc | Căn cứ nguồn / bằng chứng phải lưu |
|---|---|---|
| An toàn cơ khí | Servo OFF; không có lệnh chuyển động; vùng làm việc an toàn, không có người/dụng cụ trong vùng nguy hiểm | Checklist có tên người kiểm tra và thời điểm. Nguồn tự mô tả “No motion and no PLC origin setting” (`ABS_Home.st:1-3`). |
| Đường truyền ABS | RS-422 CN3 của servo nối PLC CH2; chỉ POU này sở hữu CH2 | Ảnh/biên bản đấu nối. CH2 là U8 và được POU cấu hình lúc khởi tạo (`ABS_Home.st:2-3`, `ABS_Home.st:32`). |
| Tránh xung đột cổng | Rút MR Configurator2/USB khỏi CN5 trước khi đọc qua CN3 | Ảnh xác nhận cáp CN5 đã rút. Đây là ràng buộc vật lý của bài test; nguồn chỉ xác nhận engine đọc ABS qua CH2 (`ABS_Home.st:307-308`). |
| Interlock bit | `M20=0`, `M21=0`, `M1000=0`, `M105=0`, và `M20/M21` phải tiếp tục OFF trong chu kỳ | Ảnh Device/Buffer Memory Batch Monitor. State 10 chỉ cho qua khi các bit này OFF (`ABS_Home.st:102-106`); `M20/M21` còn được kiểm lại ở state 20/40/50 (`ABS_Home.st:71-73`, `ABS_Home.st:202-207`, `ABS_Home.st:291`). |
| Permissive | `X0=1`, `Y0=1` | Ảnh monitor. Đây là điều kiện vào state 20 (`ABS_Home.st:102-106`). |
| QD75 an toàn | `X8..XF=0` | Ảnh monitor. `X8..XF` được kiểm trước state 20 và trước/phía trong preset (`ABS_Home.st:102-104`, `ABS_Home.st:206-207`, `ABS_Home.st:223-226`). |
| Trạng thái yêu cầu | Trước test: `M20/M21/M1000/M105=0`; không giữ `M131=1`; không tác động `M111..M114` | `M131` chỉ có hiệu lực ở cạnh lên (`ABS_Home.st:35-38`); `M111..M114` là output nội bộ của state 40 (`ABS_Home.st:232-234`, `ABS_Home.st:302-305`). |
| Monitor local label | Mở watch table có các label ở mục 3; xác nhận chúng hiển thị được (hoặc dùng `Position1/2` thay phần tử mảng) | `Position1/2` gán cùng nguồn với `diAbsPulse` (`ABS_Home.st:128-132`). |

## 2. Ngữ nghĩa một chu kỳ

| State | Ý nghĩa và điều kiện chuyển | Căn cứ nguồn |
|---:|---|---|
| 0 | Khởi tạo; tắt `M111..M114`; nếu `bAutoStart` thì sang 10 | `ABS_Home.st:80-84` |
| 10 | Chờ 3,5 s, kiểm cấu hình và interlock; đủ điều kiện thì sang 20. Nếu không đủ interlock, timer fault 10 s chỉ bắt đầu sau 3,5 s, nên fault xuất hiện khoảng 13,5 s sau khi vào state 10 | `ABS_Home.st:65-67`, `ABS_Home.st:85-109` |
| 20 | Đọc từng trục; mỗi trục cần hai mẫu `02/91` liên tiếp bằng nhau; xong J1/J2 thì sang 30 | `ABS_Home.st:110-146` |
| 30 | Dựng số 32-bit có dấu, tính scale, kiểm tràn và Pr.12/Pr.13; hợp lệ thì sang 40 | `ABS_Home.st:147-199` |
| 40 | Ghi Da.6, đặt Cd.3=9003, phát `M111` rồi `M112`, chờ start-done/not-busy, đọc lại Md.20 và phục hồi Cd.3 | `ABS_Home.st:200-288` |
| 50 | Ready; `M120=1`, `M111..M114=0`; `PositionValid=1` | `ABS_Home.st:77`, `ABS_Home.st:289-297` |
| 90 | Fault; `M121=1`, tắt `M111..M114`, xóa fresh, ngừng yêu cầu đọc | `ABS_Home.st:78`, `ABS_Home.st:292-296` |

Chu kỳ chạy một lần ở first scan và chạy lại sau **một xung cạnh lên** `M131`, chỉ khi `M122=0` và engine không Busy (`ABS_Home.st:11-18`, `ABS_Home.st:35-46`). Không giữ `M131` ON; đưa ON một lần rồi OFF.

## 3. Danh sách theo dõi

### 3.1. Raw device tối thiểu (config + Md.20)

First scan xóa `D3000..D3095` (`ABS_Home.st:27`), sau đó chỉ ghi bốn offset mỗi trục (`ABS_Home.st:28-31`). Chỉ kiểm các word sau:

| Device | Ý nghĩa | Giá trị thành công | Căn cứ nguồn |
|---|---|---|---|
| `D3000` | J1 mode (offset 0) | **2** (rotary no-wrap) | `ABS_Home.st:29` |
| `D3001` | J1 station (offset 1) | **0** | `ABS_Home.st:29` |
| `D3014` | J1 ScaleNum low (offset 14) | **30** | `ABS_Home.st:29` |
| `D3016` | J1 ScaleDen low (offset 16) | **1** | `ABS_Home.st:29` |
| `D3024` | J2 mode (offset 24) | **2** | `ABS_Home.st:31` |
| `D3025` | J2 station (offset 25) | **1** | `ABS_Home.st:31` |
| `D3038` | J2 ScaleNum low (offset 38) | **36** | `ABS_Home.st:31` |
| `D3040` | J2 ScaleDen low (offset 40) | **1** | `ABS_Home.st:31` |
| `U0\G800`, `U0\G801` | J1 Md.20 low/high, 32-bit signed | Phải bằng `diQ[1]` khi `M120=1` | Verify tuyệt đối tại `ABS_Home.st:265-275` |
| `U0\G900`, `U0\G901` | J2 Md.20 low/high, 32-bit signed | Phải bằng `diQ[2]` khi `M120=1` | Verify tuyệt đối tại `ABS_Home.st:265-275` |

Các word cấu hình high (`D3015`, `D3017`, `D3039`, `D3041`) và ZeroPulse/HomeValue (`D3010..13`, `D3034..37`) đều bị xóa bởi vòng `FOR iAxis := 0 TO 95` và không được ghi lại, nên dự kiến **0**; không cần đưa vào tiêu chí PASS trừ khi muốn xác nhận việc xóa.

### 3.2. Local label bắt buộc (bằng chứng toán học)

| Label | Ý nghĩa | Giá trị thành công | Căn cứ nguồn |
|---|---|---|---|
| `SyncState` | Trạng thái scheduler | **50** | `ABS_Home.st:12`, `ABS_Home.st:286`, `ABS_Home.st:289` |
| `SyncStep` | Bước trong state | **0** tại ready | `ABS_Home.st:12`, `ABS_Home.st:286` |
| `AbsError` | Mã lỗi ABS | **0** | `ABS_Home.st:13`, `ABS_Home.st:39` |
| `AxisIndex` | Trục đang xử lý | 1 hoặc 2 trong lúc chạy; không phải tiêu chí cuối | `ABS_Home.st:12`, `ABS_Home.st:113`, `ABS_Home.st:134` |
| `Position1` | ABS pulse J1 đã chấp nhận (bản sao của `diAbsPulse[1]`) | Bằng `diAbsPulse[1]`; dùng thay thế nếu không monitor được mảng | `ABS_Home.st:128-129` |
| `Position2` | ABS pulse J2 đã chấp nhận (bản sao của `diAbsPulse[2]`) | Bằng `diAbsPulse[2]`; dùng thay thế nếu không monitor được mảng | `ABS_Home.st:128`, `ABS_Home.st:130-131` |
| `diAbsPulse[1]` | Mẫu ABS thô J1 (2 lần đọc bằng nhau) | Giá trị động; cơ sở của `diQ[1]` | `ABS_Home.st:128`, `ABS_Home.st:126-128` |
| `diAbsPulse[2]` | Mẫu ABS thô J2 | Giá trị động; cơ sở của `diQ[2]` | `ABS_Home.st:128`, `ABS_Home.st:134-135` |
| `diQ[1]` | Vị trí quy đổi J1 | **`diAbsPulse[1] × 30`** | `ABS_Home.st:168-172`, `ABS_Home.st:191` |
| `diQ[2]` | Vị trí quy đổi J2 | **`diAbsPulse[2] × 36`** | `ABS_Home.st:168-172`, `ABS_Home.st:191` |
| `bAxisFresh[1]` | J1 có mẫu mới hợp lệ | **1** sau chu kỳ thành công | `ABS_Home.st:128`, `ABS_Home.st:298` |
| `bAxisFresh[2]` | J2 có mẫu mới hợp lệ | **1** sau chu kỳ thành công | `ABS_Home.st:128`, `ABS_Home.st:299` |
| `PositionValid1` | Vị trí J1 hợp lệ | **1** | `ABS_Home.st:298` |
| `PositionValid2` | Vị trí J2 hợp lệ | **1** | `ABS_Home.st:299` |
| `PositionValid3` | Vị trí J3 hợp lệ | **0** (`AxisMax=2`) | `ABS_Home.st:12`, `ABS_Home.st:300` |
| `PositionValid4` | Vị trí J4 hợp lệ | **0** (`AxisMax=2`) | `ABS_Home.st:12`, `ABS_Home.st:301` |
| `M120` | Ready, state 50 | **1** | `ABS_Home.st:77` |
| `M121` | Fault, state 90 | **0** | `ABS_Home.st:78` |
| `M122` | Chu kỳ đang ở state 20/30/40 | **0** sau khi hoàn tất | `ABS_Home.st:76` |
| `M111..M114` | Xung start preset J1..J4 | **0** sau khi hoàn tất | `ABS_Home.st:232-234`, `ABS_Home.st:289-290`, `ABS_Home.st:302-305` |
| `X0`, `Y0` | Permissive | **1** | `ABS_Home.st:102-106` |

## 4. Kiểm tra toán học 32-bit có dấu

Với cặp `(LO, HI)` là hai word 16-bit đang hiển thị signed decimal:

1. `LOu = LO` nếu `LO >= 0`, ngược lại `LOu = LO + 65536`.
2. `S32(LO,HI) = HI × 65536 + LOu` (HI hiểu signed 16-bit).

Đây đúng là cách nguồn dựng số: `HI*65536 + LO`, rồi cộng `65536` nếu low word âm (`ABS_Home.st:152-159`, `ABS_Home.st:265-269`).

| Trục | Đẳng thức phải kiểm | Công thức nguồn | Ghi chú |
|---|---|---|---|
| J1 | `diQ[1] = diAbsPulse[1] × 30` | `diQcalc = diHome + (diAbsPulse[1] - diZero) × ScaleNum / ScaleDen`; ở đây `diZero=diHome=0`, `ScaleNum=30`, `ScaleDen=1` | `ABS_Home.st:152-172`, `ABS_Home.st:191` |
| J2 | `diQ[2] = diAbsPulse[2] × 36` | Như trên với `ScaleNum=36`, `ScaleDen=1` | `ABS_Home.st:156-172`, `ABS_Home.st:191` |
| J1 Md.20 | `S32(U0\G800,U0\G801) = diQ[1]` | So tuyệt đối sau preset | `ABS_Home.st:265-275` |
| J2 Md.20 | `S32(U0\G900,U0\G901) = diQ[2]` | So tuyệt đối sau preset | `ABS_Home.st:265-275` |

Mode của J1/J2 đều bằng 2 (`ABS_Home.st:29`, `ABS_Home.st:31`). Nguồn chỉ thực hiện `MOD 36000000` khi Mode=0, vì vậy **Mode=2 không MOD** (`ABS_Home.st:173-176`). ZeroPulse và HomeValue bằng 0 do block được xóa trước khi chỉ bốn tham số mỗi trục được ghi (`ABS_Home.st:27-31`, `ABS_Home.st:152-155`).

## 5. Trình tự kiểm thử và bằng chứng

| Bước | Thao tác an toàn | Kỳ vọng / PASS | Bằng chứng bắt buộc |
|---:|---|---|---|
| 1 | Hoàn tất bảng điều kiện tiên quyết; servo OFF; CN5 đã rút; mở watch table raw device mục 3.1 và local label mục 3.2; xác nhận monitor được label (hoặc chuyển sang `Position1/2`) | Các interlock đúng; local label hiển thị; không chuyển động | Ảnh tổng thể an toàn + ảnh watch table có timestamp, ghi rõ label nào monitor được |
| 2 | Không phát xung nếu chu kỳ first-scan đang chạy; chờ ổn định. Nếu cần chạy lại, trong **GX Device Test chỉ cho mục test này**, servo OFF và motion inhibited, pulse `M131` đúng một lần (ON rồi OFF) | `SyncState=50`, `SyncStep=0`, `AbsError=0`; `M120=1`, `M121=0`, `M122=0`, `M111..M114=0`, `X0=Y0=1` | Ảnh trước xung, ảnh M131 ON/OFF hoặc event log, ảnh watch table cuối |
| 3 | Ghi raw config `D3000/3001/3014/3016` và `D3024/3025/3038/3040`; ghi `U0\G800/801`, `U0\G900/901`; ghi local `diAbsPulse[1..2]`, `diQ[1..2]`, `Position1/2` | Config đúng bảng 3.1; `diQ[1]=diAbsPulse[1]×30`; `diQ[2]=diAbsPulse[2]×36`; `S32(G800,G801)=diQ[1]`; `S32(G900,G901)=diQ[2]` | Bảng chép giá trị + phép tính có người kiểm tra chéo; ảnh watch table |
| 4 | Servo vẫn OFF. Ghi baseline, quay tay **chỉ J1** khoảng 1°, không chạm J2; pulse `M131` một lần; chờ hoàn tất và đọc lại | `M120=1`; `diAbsPulse[1]`/`Position1` đổi; `diQ[1]` mới = `diAbsPulse[1]` mới × 30; `S32(G800,G801)` bằng `diQ[1]`; dấu `ΔMd20_J1` bám dấu quay | Ảnh/csv trước-sau của local label và `G800/G801`, góc và chiều quay, trạng thái cuối |
| 5 | Lặp bước 4 cho **chỉ J2**, khoảng 1°, J1 đứng yên | `M120=1`; `diAbsPulse[2]`/`Position2` đổi; `diQ[2]` mới = `diAbsPulse[2]` mới × 36; `S32(G900,G901)` bằng `diQ[2]`; dấu delta bám dấu quay | Ảnh/csv trước-sau local label và `G900/G901`, góc/chiều quay, trạng thái cuối |
| 6 | Fault test không tạo alarm: khi servo OFF/motion inhibited, dùng cơ chế permissive an toàn đã phê duyệt để làm **một trong `X0` hoặc `Y0` không thỏa** trước khi pulse `M131`; không force alarm, không tác động `X8..XF`, không tác động `M111..M114` | Sau khoảng 13,5 s: `M121=1`, `M120=0`, `M111..M114=0`; không chuyển động. State 10 fault vì timeout (`ABS_Home.st:65-67`, `ABS_Home.st:102-109`) | Ảnh interlock false, ảnh trạng thái fault và thời gian; nhật ký “không chuyển động/không alarm thật” |
| 7 | Khôi phục `X0=Y0=1`; xác nhận lại toàn bộ interlock; pulse `M131` đúng một lần | Fault được clear theo cạnh `M131` khi `M122=0` và not Busy; cuối cùng `SyncState=50`, `AbsError=0`, `M120=1`, `M121=0`, `M122=0`, `M111..M114=0` (`ABS_Home.st:35-46`) | Ảnh sau khôi phục, ảnh xung M131, ảnh watch table thành công cuối |

Nếu không có cách an toàn, đã phê duyệt để làm `X0` hoặc `Y0` false, **không force input**; đánh dấu bước fault test là `CHƯA KIỂM THỬ`, không thay bằng tạo alarm thật.

## 6. Bảng kết luận PASS/FAIL

| Tiêu chí | PASS | FAIL |
|---|---|---|
| An toàn | Servo OFF, motion inhibited, vùng an toàn trong mọi bước | Bất kỳ chuyển động, servo ON hoặc mất kiểm soát vùng làm việc: dừng test |
| Chu kỳ | `SyncState=50`, `SyncStep=0`, `AbsError=0`; `M120=1`, `M121=0`, `M122=0`, `M111..M114=0`, `X0=Y0=1` | Khác bất kỳ giá trị nào |
| Config raw J1 | `D3000=2`, `D3001=0`, `D3014=30`, `D3016=1` | Khác giá trị |
| Config raw J2 | `D3024=2`, `D3025=1`, `D3038=36`, `D3040=1` | Khác giá trị |
| Toán J1 | `diQ[1]=diAbsPulse[1]×30` (hoặc `Position1×30`) và `S32(G800,G801)=diQ[1]` | Sai đẳng thức hoặc không monitor được bằng chứng |
| Toán J2 | `diQ[2]=diAbsPulse[2]×36` (hoặc `Position2×36`) và `S32(G900,G901)=diQ[2]` | Sai đẳng thức hoặc không monitor được bằng chứng |
| Fresh/valid | `bAxisFresh[1]=1`, `bAxisFresh[2]=1`, `PositionValid1=1`, `PositionValid2=1`, `PositionValid3=0`, `PositionValid4=0` | Khác giá trị |
| Quay tay J1/J2 | ABS tương ứng đổi đúng dấu; `diQ`/Md.20 cập nhật theo hệ số 30/36; chu kỳ trở lại `M120=1`; không chuyển động chủ động | Không đổi, sai dấu không giải thích được, vào fault hoặc có chuyển động |
| Fault fail-closed | Interlock false dẫn tới `M121=1`, `M120=0`, `M111..M114=0`; phục hồi + M131 trở lại ready | Start output còn ON, có chuyển động/alarm thật, hoặc không phục hồi được |

**Kết luận bắt buộc:** nghiệm thu dựa trên `diQ`/`diAbsPulse` (hoặc `Position1/2` khi không monitor được mảng) và readback Md.20. Không dùng `D3018/19` hay `D3042/43` làm bằng chứng ABS: first scan đã xóa `D3000..D3095` và chỉ bốn offset cấu hình mỗi trục được ghi lại. Việc sửa nguồn/label nằm ngoài phạm vi quy trình này.

## ĐÍNH CHÍNH 2026-11-29 (append-only)

> Toàn bộ nội dung phía trên được giữ nguyên văn; mục này chỉ bổ sung đính chính, không sửa/xoá dòng gốc.

Các số dòng trong quy trình này được viết theo bản as-built **476 dòng** (`PLC/Mitsubishi/Offline_SCARA_J1J2_review_20261128/ABS_Home.from_GX.st`, md5 `dce4e7805ddd34da21be212af5f62f52`), nên đã lệch so với repo hiện tại **486 dòng** (`PLC/Mitsubishi/ABS_Home.st`, md5 `e24cb3c87738ca8c5003c89796c20eaf`). Bảng đối chiếu đầy đủ: `Docs/ABS_HOME_SOURCE_VS_TEST_20261129.md` mục B.1.

| # | Điểm trong bản gốc | Thực tế theo repo 486 dòng | Căn cứ |
|---|---|---|---|
| 1 | Dòng 9, 44, 59 nói `D3034..D3037` (ZeroPulse/HomeValue) đều 0 | Chỉ đúng với as-built 476 dòng. Repo ghi `awCfg[34]=-1`, `awCfg[35]=-1` (`ABS_Home.st:32`) → `D3034/D3035 = HFFFF` (DINT −1), **không phải 0**. Chỉ `D3036/D3037` (HomeValue) còn 0. | `ABS_Home.st:32`; `ABS_Home.from_GX.st:31` |
| 2 | Dòng 73-74, 98-99, 111, 127-128, 133 dùng `diQ[2] = diAbsPulse[2] × 36` (kể cả `Position2×36`) | Sai với repo. Ngoài deadband (`\|diDelta\| > 10`), `diQ[2] = (raw + 1) × 36` vì `diZero = -1`; trong deadband (`\|diDelta\| ≤ 10`) mới về 0. As-built (zero = 0, không deadband) là `raw × 36`. Tại home `raw = -1`: repo → 0; as-built → −36, và −36 < Pr.13 = 0 nên chính as-built sẽ trip 904. | `ABS_Home.st:154-155,165-168,173,196`; `ABS_Home.from_GX.st:163-164` |
| 3 | Dòng 22 yêu cầu `X8..XF=0` và ngụ ý "bỏ qua XA/XB" | Với repo `AxisMax=2`, XA/XB/XE/XF bị gate và bỏ qua (`ABS_Home.st:103-106,211-212,229-230,246,261`); as-built kiểm `X8..XF` vô điều kiện (`ABS_Home.from_GX.st:102-104,206,223,239,254`). Vậy "bỏ qua XA/XB" là đặc tính **repo-only**, còn "`X8..XF=0`" **không phải** yêu cầu của repo (repo chỉ bắt buộc X8/X9/XC/XD khi `AxisMax=2`). | như trên |
| 4 | Dòng 34 gọi đích preset là `Da.6` | Code ghi `wBfm+6`; với start 9003, `wBfm = 1500 + 100*(n-1)` nên `wBfm+6` = G1506/1606 = **Cd.9**, không phải Da.6. Da.6 là G2006/G8006. | `ABS_Home.st:221-222`; `Docs/ABS_RS422_TEST_STATION1_20261121.md:592-593` |
| 5 | Toàn bộ số dòng tham chiếu trong quy trình | Viết theo as-built 476 dòng, đã cũ cho repo 486 dòng; tra `Docs/ABS_HOME_SOURCE_VS_TEST_20261129.md` mục B.1 khi đối chiếu. | — |

Bản build thực tế đang chạy trên CPU `Q06UDEH`: **CHƯA XÁC MINH**.
