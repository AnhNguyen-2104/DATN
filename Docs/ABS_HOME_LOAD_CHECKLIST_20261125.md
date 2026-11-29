# ABS_Home load checklist (2026-11-25)

POU: `ABS_Home` (Program [ST]), project `DATN_LINE\Robot_SCARA`, CPU `Q06UDEHCPU`, route `Host-192.168.3.40`.
Source: `PLC/Mitsubishi/ABS_Home.st` (1975 dong, md5 `169a7d10d46c71571e70d8207539ed4e`).
Ban do bo nho: `Docs/ABS_HOME_MEMORY_MAP_20261125.md`. Device comment: `PLC/Mitsubishi/ABS_Home_device_comments.csv`.

Day la checklist thao tac tay cho nguoi van hanh. Tai lieu nay khong phai bang chung da chay; moi muc chi duoc danh dau khi nguoi thuc hien nhin thay ket qua tren man hinh.

## 0. Truoc khi bat dau

- [ ] Servo **OFF**, khong SON, robot co lap co khi (khong co chuyen dong bat ngo).
- [ ] Khong ai khac dang mo GX Works2 (chi mot instance, khong mo song song de tranh lock `_hdb`).
- [ ] Khong bam `M123`, khong phat `GoHomeReq`.
- [ ] Da sao luu project: `Project > Save As` ra ten moi (khong ghi de ban cua nguoi khac).
- [ ] Da doc README an toan (`Docs/PLC_README_ESTOP.md`); E-stop van hoat dong doc lap voi software.

## 1. Nap device comment (tuy chon, lam truoc khi Rebuild)

1. `Tools > Device Comment Editor` (hoac mo `Global Device Comment` trong Navigation).
2. Chon `Read from CSV File...`.
3. Chon file `PLC/Mitsubishi/ABS_Home_device_comments.csv` (UTF-16LE, tab-delimited, 108 dong: 1 header + 96 D + 11 M).
4. Neu GX hoi "read after deleting comment data of target device type": chon **Yes** chi khi chap nhan xoa comment cu cua D va M (comment khong anh huong logic).
5. Kiem tra nhanh: `D3046` phai hien `ABS_J2_MAGIC - block-valid marker 16#A5C3 (-23101)`, `M120` phai hien `ABS_IF_DONE - ...`.
6. Ghi lai ket qua: neu import loi dinh dang thi ghi **CHUA XAC MINH** va bo qua buoc nay (khong bat buoc de chay).

Format da chon: **UTF-16LE + BOM, tab-delimited, CRLF, 2 cot** voi header `Device Name` / `Comment`. Can cu: CSV label GX trong repo la UTF-16LE + tab (`PLC/Mitsubishi/ABS_Home_labels_4sta_20261123.csv`); module Device Comment cua GX Works2 khai bao `CSV (tab delimited) (*.csv)` va header clipboard `Device Name<TAB>Comment` (strings cua `MELSOFT/GPPW2/GD2WndOprComment_RC_1252.dll`). Khong co file mau device-comment nao trong `PLC/Mitsubishi/Sources_20261019/GXWorks2/` (chi co `.gxw`).
Neu GX bao device khong hop le o dong dau: xoa dong header (dong 1) roi import lai; neu van loi thi ghi **CHUA XAC MINH** va bo qua (comment khong anh huong logic).

## 2. Kiem tra Local Label truoc khi build

- [ ] `AxisMax : INT` va `wBfm : INT` da co trong bang Local Label (khong co device, de auto-assign).
- [ ] `awCfg` van la `ARRAY [0..95] OF INT` voi Device `D`, Address `3000` (device tuong minh).

## 3. Rebuild All

1. `Project > Rebuild All`.
2. Mo `View > Output` (tab **Build**) va tab **Error List**.
3. Ghi lai nguyen van dong ket qua.
4. Tieu chi: **Error = 0, Warning = 0**. `CheckWarning` duoc phep giu o muc hien tai (96, toan bo la `C9300 double-coil` trong cung POU; phan tich o muc 14 cua `Docs/ABS_RS422_TEST_STATION1_20261121.md`).
5. **Dung lai** neu co loi kieu `A device ... cannot be used` (trung device) hoac GX tu choi toan hang bien o tham so `n2` cua `FROM`/`TO`. Khong khoi phuc 4 nhanh theo truc.

## 4. PLC Parameter: latch range

1. `Parameter > PLC Parameter` → tab `PLC System` → nut `Latch Range`.
2. Dong `Latch (1)`: Device = `D3000`, Points = **96** (D3000..D3095).
3. Khong de range nao khac chong lan `D3000..D3095`.
4. OK/Apply, `Project > Save`.
5. Ghi chu: tham so chi co hieu luc sau khi ghi xuong PLC va power-cycle hoac STOP → RESET → RUN.

## 5. STOP bat buoc

Vi sao phai STOP:
- Ghi chuong trinh/parameter trong RUN bi cam (b6 write-during-RUN).
- Sau `Rebuild All`, GX da gan lai device auto cho label, nen **online program change bi tu choi**; bat buoc ghi offline trong STOP.
- Ghi parameter (latch range) chi thuc hien duoc o STOP.

Thao tac: `Online > Remote Operation(S)...` → chon `STOP` → Execute → xac nhan den MODE/RUN tat.

## 6. Clear hai pool auto-assign (khong dung toi D3000..D3095)

1. `Online > Monitor > Device Batch Monitor` (hoac `Debug > Device Test`).
2. Clear word pool: `D6144..D12287` (6144 points) ve **0**.
3. Clear bit pool: `M4096..M8191` (4096 points) ve **0**.
4. **Khong** clear `D3000..D3095` (config latched), **khong** clear toan bo D, **khong** dung "clear device memory"/format.
5. Kiem tra lai: `D3000..D3023` va `D3024..D3047` giu nguyen gia tri cu (hien tai dang la 0 vi chua khoi tao — chap nhan); `M111..M114`, `M120..M123`, `M129..M131` deu OFF (cac bit nay nam ngoai pool nen khong bi clear).

## 7. Write to PLC

1. `Online > Write to PLC...`.
2. Trong cay dich, chi tick:
   - [ ] **`GX Works2(Structured Project)`**
   - [ ] **`Parameter`** (gồm PLC Parameter/latch range)
3. **Khong tick `Device Data`** va khong tick bat ky muc "device memory"/"initial value" nao.

Vi sao `Device Data` phai de trong: buffer device trong project thuong dang la 0 hoac gia tri cu; ghi no xuong se de `D3000..D3095` va pha checksum/magic, mat config latched. Config chi duoc tao lai bang M129/M130 tren may, khong duoc ghi tu project.

4. Execute. Doc hop thoai ket qua; bat ky loi nao → dung, khong RUN.

## 8. Verify va RUN

1. `Online > Verify with PLC...` → radio `Verify` → chon `Program + Parameter` → Execute. Yeu cau Match (khong `Dest. only`/`Source only`). Neu khong chon duoc dong (gioi han UI), ghi **CHUA XAC MINH**.
2. `Online > Remote Operation(S)...` → `RUN` → Execute → xac nhan den RUN sang, ERR/USER/BAT./BOOT tat.
3. `Online > Monitor > Program List...`: `ABS_Home` phai co Execution Count tang dan va **chi xuat hien mot lan** (khong dong thoi chay qua MAIN1 va Scan Program).

## 9. Kiem tra sau RUN (thu tu gia tri ky vong)

1. Ngay sau RUN, `D3000..D3095` = 0 → `SyncState = 90`, `AbsError = 903` (config/magic/checksum khong hop le). Day la **du kien**, khong phai su co.
2. Luc nay `M122 = FALSE`, nen co the pulse `M129`:
   - `Debug > Device Test` → `M129` ON, doi ≥ 1 scan (~10 ms), OFF.
   - M129 ghi tham so tho cho `AxisMax` khoi (2 khoi) va dat `bApplyCfg := TRUE`, nen M130 chay ngay trong cung scan.
3. Sau do pulse `M130` (ON roi OFF) de chac chan tinh lai ScaleNum/ScaleDen + Magic + checksum.
4. **Tien dieu kien bat buoc** (neu sai, lenh **im lang khong chay**, khong co canh bao): `M122 = FALSE`, `Busy = FALSE`, `X89 = X8A = X8B = OFF`, `GoHomeBusy = FALSE` — can cu `ABS_Home.st:173`. Sau do pulse `M131` (ON >= 200 ms roi OFF) de clear fault va dua `SyncState` ve 0. `M129`/`M130`/`M131` deu bat bang **suon len** (`ABS_Home.st:142-144`) nen phai giu ON dai hon 1 scan. Neu `SyncState` van 90 sau khi pulse → kiem tra tien dieu kien, **khong** pulse lai lien tuc.
5. Ky vong tiep theo: `SyncState` di 0 → 10 → (**901**) vi `X0` (QD75 READY) va `Y0` dang OFF; bao `AbsError = 901` sau khoang 13,5 s (`StartupTimer` 3,5 s + `StartupFaultTimer` 10 s). Chuoi dung: **903 → 901**.
6. Kiem tra `D3000..D3023` (J1) va `D3024..D3047` (J2): `+0 MODE` = 2, `+1 STATION` = 0 / 1, `+2 PULSES` = 10000, `+22 MAGIC` = -23101, `+23 CHECKSUM` khac 0 va khop phep tinh `(sum +0..+17 + 42435) mod 65536`.
7. `D3048..D3095` (J3/J4) van 0 — dung, vi `AxisMax = 2`.
8. Khi `X0`/`Y0` da ON va khong co alarm: `SyncState = 50`, `AbsError = 0`, `M120 = TRUE`, `M121 = M122 = FALSE`, `PositionValid1/2 = TRUE`, `PositionValid3/4 = FALSE`.
9. Quay tay J1 roi J2 khoang 1 do (servo OFF): `U0\G800/801` va `U0\G900/901` thay doi khoang 100000 counts. `U0\G18-19` (J1 `Pr.12`) va `U0\G168-169` (J2 `Pr.12`) da do luc 05:00 la **26.672.320** (`0x0196FCC0`), KHONG phai 27.000.000 — day la gia tri dung de doi chieu, khong phai loi. Gioi han nay chat hon ke hoach ~0,33 trieu (~3,3 do). Muc nay la **CHUA XAC MINH - physical** cho toi khi co nguoi tai may.
Canh bao 904: voi `diQcalc = ABS * 30` (J1) / `ABS * 36` (J2), chi ~21% (J1) / ~18% (J2) dai encoder 22-bit lot qua nguong `diQcalc <= 26.672.320`; neu ABS roi vao phan con lai thi `AbsError = 904` la dung ky thuat, khong phai loi doc ABS. Muon noi rong thi phai sua `Pr.12` (khong tu doi).
Ghi chu: `M129` mot minh da dat `bApplyCfg := TRUE` va M130 chay ngay trong cung scan (`ABS_Home.st:228-232`); pulse them `M130` la idempotent. Xac nhan M129 da an bang `D3022 = -23101` (J1) va `D3046 = -23101` (J2).

## 10. Neu hong

- Build loi code → sua code, giu nguyen backup; khong rollback project.
- PLC khong dung sau khi ghi → `Online > Remote Operation` RUN lai, hoac khoi phuc project tu backup `_scratch/20261125/work/project_backup/` theo `ROLLBACK.md`.
- Tuyet doi khong dung Force de "chay tam", khong bypass E-STOP/STO.
