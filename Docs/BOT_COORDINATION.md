# BOT_COORDINATION — DATN (2026-11-29)

Mục đích: nhiều bot cùng làm trên một repo và một dây máy thật. Tài liệu này chốt vùng ghi, tài nguyên dùng chung và thủ tục cấp "live slot" để không xung đột.

## 1. Vùng ghi (single-writer)
| Bot | Được ghi | Được đọc |
|---|---|---|
| `Scara_Robot` | `PLC/Mitsubishi/DATN_LINE/Robot_SCARA/`, `PLC/Mitsubishi/ABS_Home.st`, `Docs/ABS_*` | tất cả |
| `Gantry_Robot` | `PLC/Mitsubishi/DATN_LINE/Robot_GANTRY/`, `PLC/Mitsubishi/Tracking_4V_QD62.st`, `Docs/GANTRY_*`, `Docs/GX_*` | tất cả |
| `WFP` | `App/`, `ReleaseCandidate/`, `Docs/APP_*` | tất cả |
| `Master-DATN` | `AGENTS.md`, `Docs/README.md`, `Docs/MIGRATION_*`, `Docs/TAG_MATRIX.md`, `Docs/BOT_COORDINATION.md`, git commit/push | tất cả |

Hai bot không bao giờ ghi cùng một file/thư mục. Cần sửa chéo → gửi yêu cầu cho chủ sở hữu hoặc master.

## 2. Tài nguyên dùng chung (chỉ một người dùng tại một thời điểm)
- Nạp chương trình xuống PLC (Write to PLC) và chạy thử chức năng.
- Mở/Save project GX Works2 tương ứng (mỗi project chỉ một người giữ).
- Điều khiển băng tải, camera, servo, van keo.
- Lịch sử Git (chỉ master commit/push).

## 2.1. Computer Use Gate
- Bot phải gửi yêu cầu cho `Master-DATN` trước khi gọi computer use: cửa sổ/ứng dụng, mục tiêu, thao tác, có Save/Download hay không, rollback.
- Mặc định khi chủ chưa nói đang dùng máy: Master có thể cấp computer use cho bot theo công việc đã giao; bot báo bắt đầu/kết thúc và không tự mở rộng phạm vi.
- Quyền computer use không tự cấp quyền Download/Write PLC, Run/Stop, force, enable servo hoặc thay đổi an toàn.

## 2.2. Chế độ sử dụng máy của chủ
- Chủ giao một việc cụ thể = mặc định Master có thể cấp computer use cho bot để làm đúng việc đó, không cần hỏi lại.
- Chủ nhắn **“tôi dùng máy”**: mọi bot dừng computer use ngay; không click, gõ phím, takeover hoặc tiếp tục phiên đang chạy.
- Nếu bot phát hiện chủ di chuột, bấm phím, đưa cửa sổ lên trước hoặc có input cạnh tranh: bot dừng ngay, thu hồi quyền, ghi/chụp trạng thái hiện tại, không tự tiếp tục. Chỉ tiếp tục sau khi chủ cho phép lại.

## 2.3. QA loop sau mỗi bot
- Bot thực thi báo xong phải gửi Master report + evidence và yêu cầu `bot:Check` review độc lập.
- `Check PASS`: Master mới chốt mốc, merge hoặc cho phép Download.
- `Check FAIL/HOLD`: Check gửi finding cụ thể `file:dòng`/POU/device về đúng bot sở hữu; bot sở hữu sửa, chạy lại build/test, tạo evidence/checkpoint mới và yêu cầu Check review lại.
- Không được tự sửa chéo slice; không bỏ qua FAIL/HOLD. Xung đột địa chỉ PLC hoặc quyết định an toàn phải chuyển Master/chủ.

## 2.4. Ownership theo trạm
- `Scara_Robot` sở hữu **toàn bộ trạm SCARA**: mọi chương trình PLC, logic, device contract, camera/tray và chương trình phát sinh của trạm SCARA.
- `Gantry_Robot` sở hữu **toàn bộ trạm GANTRY**: mọi chương trình PLC, logic, QD62D, queue/tracking và chương trình phát sinh của trạm GANTRY.
- `WFP` sở hữu **toàn bộ App/WPF**.
- Không chia ownership theo từng device. Device trùng giữa hai PLC độc lập chỉ là finding tích hợp do Master ghi nhận; không giao chéo và không tự coi là blocker của bot trạm kia.

## 2.5. Check là QA dùng chung
- `Check` là QA bot dùng chung cho **tất cả** bot/trạm: `Gantry_Robot`, `Scara_Robot`, `WFP` và bot mới.
- `Check` không sở hữu source hoặc slice; chỉ review độc lập build/test/diff/evidence/hash/readback/safety contract.
- FAIL/HOLD phải gửi finding về đúng bot thực thi; bot đó sửa và gửi Check review lại.

## 3. Thủ tục cấp live slot
1. Bot gửi `question` cho `bot:Master-DATN`: project, CPU/IP, mục đích, thời lượng dự kiến, các bước test, cách rollback.
2. Master chỉ cấp khi không có slot khác đang chạy; ghi vào bảng §4 (giờ bắt đầu, người giữ).
3. Người giữ slot, theo đúng thứ tự: backup có thể phục hồi → sửa → Build/Rebuild All **0 Error** → ghi SHA-256 `_hdb`/`.gxw` → nạp → test theo checklist → lưu bằng chứng vào `Docs/evidence/` → báo cáo → trả slot.
4. Người không giữ slot: chỉ đọc phần cứng; được tiếp tục việc offline (tài liệu, code, build C#).
5. Dừng khẩn: bất kỳ người nào có mặt được bấm E-Stop; người giữ slot dừng ngay, ghi lại, báo master.
6. Slot quá hạn 2× thời lượng dự kiến mà không báo → master thu hồi.

## 4. Sổ live slot
| Ngày | Người giữ | Đích | Mục đích | Bắt đầu | Kết thúc | Kết quả |
|---|---|---|---|---|---|---|
| — | — | — | — | — | — | — |

## 5. Kiểm soát thay đổi
- Trước mỗi lần ghi: backup vào `Docs/backups/` hoặc `PLC/Mitsubishi/_backup_*`; ghi hash trước/sau.
- Build/Rebuild phải 0 Error mới được nạp; cảnh báo phải ghi lại.
- Không nạp khi: thiếu người tại máy, vùng nguy hiểm có người/dụng cụ, E-Stop chưa kiểm, hoặc chưa có slot.
- Bằng chứng: ảnh + readback + hash trong `Docs/evidence/<TÊN>_<YYYYMMDD>/`.

## 6. Xung đột thiết bị đã biết
`Robot_SCARA` (ABS_Home) và `Robot_GANTRY` (Tracking) cùng dùng `M120..M123` với nghĩa khác nhau. Không chạy/nạp cả hai trên cùng một CPU cho tới khi xung đột được giải quyết và ghi bằng chứng (xem `Docs/ABS_HOME_DEVICE_CONFLICT_AUDIT_20261125.md`).
**Phạm vi chức năng (chủ chốt 2026-11-29):** `SCARA` **không** tracking vật trên băng tải. SCARA chỉ gắp vật tại điểm gắp cố định (CAM2, station 02) rồi đặt vào tray; đầu vào là pose gắp tại station + ProductId, đầu ra là slot tray kế tiếp. Camera 2 là camera tĩnh tại điểm gắp, không phải camera tracking. Toàn bộ code tracking trên băng tải (`Tracking_4V_QD62.st`, `Track_Encoder.st`, `Track_Geometry.st`, MidlineTracker/encoder/4-vertex) thuộc `Robot_GANTRY` + Camera 1. `Camera2Pipeline.cs` + `OfflineTrayAllocator.cs` (đang park trong `App/Vision/PlateVision50.csproj`) là pipeline offline của SCARA, không dùng cho tracking.

## 7. Git — mỗi bot một nhánh
- `main` = nhánh tích hợp. Chỉ `Master-DATN` merge và push `main`.
- Mỗi bot có nhánh và worktree riêng:

| Bot | Nhánh | Worktree (vùng ghi) |
|---|---|---|
| `Scara_Robot` | `bot/scara` | `E:\Orca\worktrees\scara` |
| `Gantry_Robot` | `bot/gantry` | `E:\Orca\worktrees\gantry` |
| `WFP` | `bot/wpf` | `E:\Orca\worktrees\wpf` |

- Bot commit + push **chỉ nhánh của mình**; không commit/push `main`, không force-push, không sửa nhánh bot khác.
- Trước khi báo xong: `git fetch origin`, `git merge origin/main` vào nhánh mình; xung đột trong phạm vi mình tự xử lý, xung đột chéo → dừng và báo master.
- `E:\Orca\DATN` (main) là bản tích hợp, nơi giữ project GX live và evidence chưa track; bot chỉ đọc. Sửa GX binary diễn ra tại đây theo live slot, master commit.
- Không commit `Docs/backups/`, `_scratch/`, `ReleaseCandidate/`, `.agents/`.
