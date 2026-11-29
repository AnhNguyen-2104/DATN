# Backup dự án GX Works2 — Robot_SCARA

## Thông tin chung

- **Dự án nguồn:** `E:/Orca/DATN/PLC/Mitsubishi/DATN_LINE/Robot_SCARA` (dự án GX Works2 đang mở)
- **Đích sao lưu:** `E:/Orca/DATN/Docs/BACKUP_CCLINK_CONVEYOR_20261112_0312/Robot_SCARA`
- **Thời điểm sao lưu:** 2026-11-12 03:13:52 (giờ máy, GMT+7)
- **Phương pháp:** `robocopy /E /XF _dup /R:1 /W:1` — sao chép trên đĩa, chỉ đọc đối với dự án nguồn. Không mở GX Works2, không sửa dự án nguồn, không build.
- **Trạng thái:** Đã sao lưu **11/11 tệp** thành công, tất cả SHA-256 khớp giữa nguồn và đích.
- **Tổng dung lượng:** **1.177.220 byte** (~1,12 MiB)

## Trạng thái dự án tại thời điểm sao lưu

Dự án đã được **lưu (save) trong GX Works2 trước khi sao lưu**, nên bản sao trên đĩa phải phản ánh trạng thái đã lưu: **34 nhãn (label) Conveyor** và **text Conveyor dạng native** trong dự án. Bản sao lưu đĩa này không chứa bất kỳ thay đổi nào chưa lưu trong bộ nhớ GX.

## Bảng tệp đã sao lưu (kích thước + SHA-256)

| # | Tệp | Byte (nguồn) | Byte (đích) | SHA-256 (nguồn = đích) | Kết quả |
|---|-----|-------------:|------------:|------------------------|---------|
| 1 | `_hdb` | 678400 | 678400 | `B58BCD5BBC0EFD5037AFEAB956B6EAA18A0699743F9320B705222A8AE120A4F6` | OK |
| 2 | `checkout.xml` | 12029 | 12029 | `FB7C17FEDCD901AA60771F25F40CC8D396E338BE3ADA51254E02197241952F00` | OK |
| 3 | `dataprotection.xml` | 61440 | 61440 | `BA8FB2E9B3D132F6FD63BDD8FFB99666DA4AA32FBFD23C235E69765860B01A62` | OK |
| 4 | `history.xml` | 32967 | 32967 | `1795EB70DA3BF5853789D2024DFF1128C5C5E1ADC2C3D25B84EFF9C1C4D0E892` | OK |
| 5 | `label.xml` | 372 | 372 | `38F3403C1B451ABE65BD78B6DDAD2C1386FBE0D275FF423B67AE9BF92E28938A` | OK |
| 6 | `labellink.xml` | 394 | 394 | `C78A7BF3FF44BEE2943D24AFD87A6BCE82C636BB7B9025A5AF9AECFD243C32A7` | OK |
| 7 | `Project.gd2` | 0 | 0 | `E3B0C44298FC1C149AFBF4C8996FB92427AE41E4649B934CA495991B7852B855` | OK |
| 8 | `projectdatalist.xml` | 34890 | 34890 | `00D0575C1CDB5CB62A9E5F24582098C4C4882E07D04B1EAE110E6CDDEBAEBC0D` | OK |
| 9 | `securitylevel.xml` | 163840 | 163840 | `C5AF25C453A76F2128E8BC9E62DBDD902EED0BB748809AEB1BDAC2263231CCB5` | OK |
| 10 | `storedhistory.xml` | 376 | 376 | `3DA86CE4992D04520A7362157853DF7D4F2082B05EBFD017A950CB676D21496B` | OK |
| 11 | `user.xml` | 192512 | 192512 | `6532209249E102B7CB0C7CD73B591CCE1B40C6F6FD586082655C0D6764CC8DDE` | OK |

Tệp không có nội dung: `Project.gd2` là tệp 0 byte trong chính dự án nguồn; SHA-256 của nó là hash chuẩn của chuỗi rỗng.

## Tệp KHÔNG được sao chép

| Tệp | Lý do |
|-----|-------|
| `_dup` | Tệp 0 byte do GX Works2 tạo và giữ khóa trong khi dự án đang mở; sao chép bị từ chối truy cập (access denied). Đã loại trừ có chủ đích (`/XF _dup`) để một tệp bị khóa không làm hỏng toàn bộ quá trình sao lưu. Không có dữ liệu dự án bị mất do đây là tệp tạm 0 byte. |

Không có tệp `.tmp` nào trong nguồn tại thời điểm sao lưu.

## Giới hạn quan trọng

Sao lưu đĩa (copy file) **KHÔNG** bao gồm trạng thái bộ nhớ chưa lưu của GX Works2. Mọi thay đổi chỉ tồn tại trong phiên GX đang mở mà chưa ghi ra đĩa sẽ không có trong bản sao này. Tuy nhiên, dự án đã được **lưu trước khi sao lưu**, nên bản sao này phản ánh đúng trạng thái đã lưu (bao gồm 34 nhãn Conveyor và text Conveyor native). Để khôi phục đầy đủ, mở thư mục đích `Robot_SCARA` bằng GX Works2; không ghi đè lên dự án nguồn.

## Khôi phục

1. Đóng hoặc không sử dụng dự án nguồn.
2. Mở GX Works2 và trỏ tới `E:/Orca/DATN/Docs/BACKUP_CCLINK_CONVEYOR_20261112_0312/Robot_SCARA`.
3. Luôn giữ nguyên bản gốc; chỉ ghi đè từ backup khi thực sự cần khôi phục.
