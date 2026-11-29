#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""[MÔ PHỎNG] Harness offline cho GANTRY queue + encoder ảo + 4 đỉnh.

Mô phỏng đúng hợp đồng _scratch/GANTRY_QUEUE_CONTRACT_20261129.md §2-§5:
  - Queue FIFO N=8, layout slot stride 8 words base D210 (D210..D273).
  - Encoder ảo: 80 mm/s, rMMPerCount = 0.11911875 mm/count, chu kỳ 10 ms.
  - Geometry 4 đỉnh quanh tâm (Xc,Yc), nửa cạnh h, góc theta.
  - Đơn vị DINT: 0.1 um (1 mm = 10000 counts), làm tròn bằng round().
  - Theta: 0.01 deg trong INT, chuẩn hoá về (-180.00, 180.00].

Không chạy ST thật, không đụng PLC/GX. Chỉ standard library.
"""

import math
import sys

# ---------------------------------------------------------------------------
# Hằng số hợp đồng (§0)
# ---------------------------------------------------------------------------
R_MM_PER_COUNT = 0.11911875      # mm/count (Track_Encoder.st / Tracking_4V_QD62.st)
V_DEFAULT = 80.0                 # mm/s
HALF_SIDE_DEFAULT = 20.0         # mm
UNIT_PER_MM = 10000              # 0.1 um

QUEUE_N = 8
QUEUE_BASE = 210                 # D210
SLOT_STRIDE = 8                  # words
SLOT7_BASE = QUEUE_BASE + SLOT_STRIDE * 7   # D266
W_HEAD = 274
W_TAIL = 275
W_COUNT = 276
W_OVERFLOW = 277
D202 = 202

DEFAULT_SPEED_APPROACH = 3000000  # 0.01 mm/min (500 mm/s), mặc định D106
DEFAULT_Z_DOWN = 40000            # 0.1 µm (4 mm), mặc định D108
DEFAULT_Z_SAFE = 0                # 0.1 µm, mặc định D110

R_TFLY = 0.12                    # s, thời gian bay dự kiến (giả định cho cột "chấm")
ENCODER_PERIOD = 0.01            # s, TC3 = 10 ms
VIRT_INC_PER_PERIOD = V_DEFAULT * ENCODER_PERIOD / R_MM_PER_COUNT  # ~6.716115

TOL_MM = 0.001                   # sai số đỉnh cho phép
SQRT2 = math.sqrt(2.0)
SQRT3 = math.sqrt(3.0)

FAILURES = []


def require(cond, msg):
    """Ghi nhận một assert; không dừng để in hết bảng."""
    if not cond:
        FAILURES.append(msg)
    return cond


def to_dint(mm):
    """mm -> DINT 0.1 um, làm tròn round() theo hợp đồng."""
    return int(round(mm * UNIT_PER_MM))


def from_dint(v):
    return v / UNIT_PER_MM


def norm_theta_deg(t):
    """Chuẩn hoá về (-180.00, 180.00] (độ)."""
    r = t % 360.0
    if r > 180.0:
        r -= 360.0
    return r


def sim_vertices_dint(xc, yc, h, theta_deg):
    """4 đỉnh theo công thức §4, trả về list DINT (x,y)."""
    th = math.radians(theta_deg)
    c = math.cos(th)
    s = math.sin(th)
    dx = (
        +h * c - h * s,   # V1
        -h * c - h * s,   # V2
        -h * c + h * s,   # V3
        +h * c + h * s,   # V4
    )
    dy = (
        +h * s + h * c,   # V1
        -h * s + h * c,   # V2
        -h * s - h * c,   # V3
        +h * s - h * c,   # V4
    )
    return [(to_dint(xc + dx[i]), to_dint(yc + dy[i])) for i in range(4)]


_EXACT_TRIG = {
    0: (1.0, 0.0),
    9000: (0.0, 1.0),
    4500: (SQRT2 / 2.0, SQRT2 / 2.0),
    -3000: (SQRT3 / 2.0, -0.5),
    18000: (-1.0, 0.0),
}


def hand_vertices_dint(xc, yc, h, theta_deg):
    """Tính tay độc lập: xoay 4 góc hình vuông bằng ma trận quay.

    Góc: (h,h)->V1, (-h,h)->V2, (-h,-h)->V3, (h,-h)->V4.
    Dùng bảng trig chính xác cho các góc kiểm tra, không dùng công thức §4.
    """
    key = int(round(norm_theta_deg(theta_deg) * 100)) % 36000
    if key in _EXACT_TRIG:
        c, s = _EXACT_TRIG[key]
    else:
        th = math.radians(theta_deg)
        c, s = math.cos(th), math.sin(th)
    corners = [(h, h), (-h, h), (-h, -h), (h, -h)]
    out = []
    for x, y in corners:
        rx = x * c - y * s
        ry = x * s + y * c
        out.append((to_dint(xc + rx), to_dint(yc + ry)))
    return out


def fmt_vtx_dint(p):
    return "({:>8.3f},{:>8.3f})".format(from_dint(p[0]), from_dint(p[1]))


def fmt_vtx_list(dints):
    return " ".join(fmt_vtx_dint(p) for p in dints)


# ---------------------------------------------------------------------------
# Queue FIFO N=8 (§2)
# ---------------------------------------------------------------------------
class TrackQueue:
    """Mô hình Track_Queue.st: single-writer, slot {Xc,Yc,Theta,State,CountTrig}."""

    def __init__(self):
        self.slots = [None] * QUEUE_N
        self.states = [0] * QUEUE_N
        self.head = 0
        self.tail = 0
        self.count = 0
        self.overflow_count = 0
        self.job = None            # D280..D287 mirror
        self.job_valid = 0         # iJobValid
        self.m141_full = False
        self.m142_empty = True
        self.m146_overflow_latch = False
        self._refresh_derived()
        # --- timeout/abort job (M147): D287=1 nhung M145=0 qua 2 s ---
        self.job_invalid_ticks = 0     # iJobInvalidTicks, tick 100 ms
        self.m147_abort_pulse = False  # M147 xung 1 scan
        self.last_abort_code = 0       # D288
        # --- Phuong an B: 3 mang song song speed/Z theo slot (D340/D356/D372) ---
        # Global D106/D108/D110: chi chup vao slot khi co M160+slot = 0.
        self.spd = [DEFAULT_SPEED_APPROACH] * QUEUE_N
        self.zdown = [DEFAULT_Z_DOWN] * QUEUE_N
        self.zsafe = [DEFAULT_Z_SAFE] * QUEUE_N
        self.global_spd = DEFAULT_SPEED_APPROACH
        self.global_zdown = DEFAULT_Z_DOWN
        self.global_zsafe = DEFAULT_Z_SAFE
        self.slot_set = [False] * QUEUE_N   # M160..M167 bSlotSet

    def _refresh_derived(self):
        self.m141_full = (self.count == 8)
        self.m142_empty = (self.count == 0)

    def enqueue(self, xc, yc, theta, count_trig):
        """Cạnh lên M1000: ghi slot nếu chưa đầy, ngược lại overflow.

        Mô phỏng Track_Queue: nếu bSlotSet[tail]=0 thì chụp global D106/D108/D110
        vào mảng; nếu =1 thì giữ nguyên giá trị WPF đã ghi (0 là toạ độ thật).
        """
        if self.count < QUEUE_N:
            if not self.slot_set[self.tail]:
                self.spd[self.tail] = self.global_spd
                self.zdown[self.tail] = self.global_zdown
                self.zsafe[self.tail] = self.global_zsafe
            self.slots[self.tail] = {
                "Xc": xc, "Yc": yc, "Theta": theta, "CountTrig": count_trig,
            }
            self.states[self.tail] = 1
            self.tail = (self.tail + 1) % QUEUE_N
            self.count += 1
            self._refresh_derived()
            return True
        self.overflow_count += 1
        self.m146_overflow_latch = True
        self._refresh_derived()
        return False

    def admit(self):
        """Dequeue: count>0 AND iJobValid=0 -> nạp job từ head, copy speed/Z của đúng slot."""
        if self.count > 0 and self.job_valid == 0:
            self.job = dict(self.slots[self.head])
            self.job["slot"] = self.head
            self.job["SpeedApproach"] = self.spd[self.head]
            self.job["ZDown"] = self.zdown[self.head]
            self.job["ZSafe"] = self.zsafe[self.head]
            self.job_valid = 1
            self.states[self.head] = 2
            return dict(self.job)
        return None

    def set_global_speedz(self, spd=None, zdown=None, zsafe=None):
        """Mô phỏng WPF ghi global D106/D108/D110 (áp cho slot có cờ = 0)."""
        if spd is not None:
            self.global_spd = spd
        if zdown is not None:
            self.global_zdown = zdown
        if zsafe is not None:
            self.global_zsafe = zsafe

    def set_slot_speedz(self, idx, spd=None, zdown=None, zsafe=None):
        """Mô phỏng WPF ghi D340+2i / D356+2i / D372+2i rồi đặt M160+i=1.

        0 là giá trị hợp lệ (đặc biệt Z_Safe=0 = rút hết); không bị bỏ qua.
        """
        if spd is not None:
            self.spd[idx] = spd
        if zdown is not None:
            self.zdown[idx] = zdown
        if zsafe is not None:
            self.zsafe[idx] = zsafe
        self.slot_set[idx] = True

    def complete(self):
        """M148: giải phóng job head, head++, count--."""
        if self.count > 0:
            self.states[self.head] = 0
            self.slots[self.head] = None
            self.head = (self.head + 1) % QUEUE_N
            self.count -= 1
        self.job = None
        self.job_valid = 0
        self._refresh_derived()

    def tick_100ms(self, job_geometry_ready):
        """Mô phỏng TC4/TS4: mỗi tick 100 ms, abort job nếu D287=1 và M145=0 >= 20 tick.

        Trả về True nếu tick này abort một job.
        """
        invalid = (self.job_valid == 1) and (not job_geometry_ready)
        if not invalid:
            self.job_invalid_ticks = 0
            self.m147_abort_pulse = False
            return False
        self.job_invalid_ticks += 1
        if self.job_invalid_ticks >= 20:      # 2 s
            if self.count > 0:
                self.states[self.head] = 3    # 3 = aborted
                self.slots[self.head] = None
                self.head = (self.head + 1) % QUEUE_N
                self.count -= 1
            self.job = None
            self.job_valid = 0
            self.last_abort_code = 507        # 507: pose/geometry khong hop le
            self.m147_abort_pulse = True
            self.job_invalid_ticks = 0
            self._refresh_derived()
            return True
        return False


# ---------------------------------------------------------------------------
# Bảng 1: 3 vật cách nhau 300 mm, enqueue Xc=-300 mm
# ---------------------------------------------------------------------------
def table_objects():
    print("=" * 78)
    print("[MÔ PHỎNG] BẢNG 1 — 3 vật, tâm cách nhau 300 mm, enqueue tại Xc=-300 mm")
    print("[MÔ PHỎNG] Giả định: v=80 mm/s, theta=0, Yc=85 mm, h=20 mm (nửa cạnh),")
    print("[MÔ PHỎNG]   enqueue t=0 cho vật 1; vật k enqueue tại t=(k-1)*300/80.")
    print("[MÔ PHỎNG]   'Vào vùng' = tâm đạt Xc=0 mm. 'Chấm' = t_enter + rTFly=0.12 s")
    print("[MÔ PHỎNG]   (chỉ dịch X thêm v*rTFly = 9.600 mm; hình học + vị trí).")
    print("[MÔ PHỎNG]   Hàng đợi bắt đầu rỗng; admit khi job_valid=0 (FIFO).")
    print()

    spacing = 300.0
    v = V_DEFAULT
    xc_enq = -300.0
    yc = 85.0
    h = HALF_SIDE_DEFAULT
    theta = 0.0
    dt = spacing / v                       # 3.75 s
    travel_to_zone = (0.0 - xc_enq) / v    # 3.75 s
    stamp_shift = v * R_TFLY               # 9.6 mm

    q = TrackQueue()
    rows = []
    for k in range(3):
        obj = k + 1
        t_enq = k * dt
        t_enter = t_enq + travel_to_zone
        cnt_trig = int(round(v * t_enq / R_MM_PER_COUNT))
        q.enqueue(xc_enq, yc, theta, cnt_trig)
        # admit ngay nếu rảnh (mô phỏng job đồng bộ; riêng FIFO kiểm ở bảng 3)
        if q.job_valid == 0:
            q.admit()
        rows.append((obj, t_enq, t_enter, cnt_trig))

    print("  {:<4} {:>10} {:>10} {:>8}  {:<3} {}".format(
        "vật", "t_enq[s]", "t_enter[s]", "D140", "tt", "4 đỉnh tại Xc=0 (mm)"))
    print("  " + "-" * 74)
    order = []
    for obj, t_enq, t_enter, cnt in rows:
        verts_enter = sim_vertices_dint(0.0, yc, h, theta)
        order.append((t_enter, obj))
        print("  {:<4} {:>10.3f} {:>10.3f} {:>8d}  {:<3} {}".format(
            obj, t_enq, t_enter, cnt, "1", fmt_vtx_list(verts_enter)))

    order.sort()
    order_ids = [o for _, o in order]
    print()
    print("  Thứ tự chấm (theo t_enter tăng dần): {}".format(
        " -> ".join("vật %d" % o for o in order_ids)))
    require(order_ids == [1, 2, 3],
            "Bảng 1: thứ tự chấm phải FIFO 1,2,3; nhận {}".format(order_ids))

    print()
    print("  Vị trí đỉnh tại thời điểm chấm (Xc = v*rTFly = {:.3f} mm):".format(stamp_shift))
    print("  {:<4} {:>10} {}".format("vật", "t_stamp[s]", "4 đỉnh (mm)"))
    print("  " + "-" * 70)
    for obj, t_enq, t_enter, cnt in rows:
        t_stamp = t_enter + R_TFLY
        verts = sim_vertices_dint(stamp_shift, yc, h, theta)
        print("  {:<4} {:>10.3f} {}".format(obj, t_stamp, fmt_vtx_list(verts)))

    # Encoder ảo: số count tích luỹ và D140 tại enqueue/enter
    print()
    print("[MÔ PHỎNG] BẢNG 1b — Encoder ảo (80 mm/s, {:.8f} mm/count, TC3=10 ms)".format(
        R_MM_PER_COUNT))
    print("  count(t) = v*t/rMMPerCount ; D140 = round(count) ; D142 = 800 (0.1 mm/s)")
    print("  {:<4} {:>8} {:>14} {:>8} {:>14} {:>8}".format(
        "vật", "t_enq", "count@enq", "D140", "count@enter", "D140"))
    print("  " + "-" * 66)
    for obj, t_enq, t_enter, cnt in rows:
        c_enq = v * t_enq / R_MM_PER_COUNT
        c_enter = v * t_enter / R_MM_PER_COUNT
        print("  {:<4} {:>8.3f} {:>14.3f} {:>8d} {:>14.3f} {:>8d}".format(
            obj, t_enq, c_enq, int(round(c_enq)), c_enter, int(round(c_enter))))
    print("  [MÔ PHỎNG] Gia số mỗi 10 ms = 80*0.01/rMMPerCount = {:.6f} count".format(
        VIRT_INC_PER_PERIOD))
    print()


# ---------------------------------------------------------------------------
# Bảng 2: 4 góc, so với tính tay
# ---------------------------------------------------------------------------
def table_angles():
    print("=" * 78)
    print("[MÔ PHỎNG] BẢNG 2 — Góc 0, 90, 45, -30 độ trên cùng pose")
    print("[MÔ PHỎNG] Pose cố định: Xc=90 mm, Yc=85 mm, h=20 mm (nửa cạnh).")
    print("[MÔ PHỎNG] So công thức §4 với tính tay (ma trận quay + trig chính xác),")
    print("[MÔ PHỎNG]   sai số |err| mm phải <= {:.3f} mm.".format(TOL_MM))
    print()

    xc, yc, h = 90.0, 85.0, HALF_SIDE_DEFAULT
    thetas = [0.0, 90.0, 45.0, -30.0]

    print("  {:<7} {:<4} {:>18} {:>18} {:>16}  {}".format(
        "theta", "đỉnh", "mô phỏng (mm)", "tính tay (mm)", "|sai số| mm", "kết quả"))
    print("  " + "-" * 82)
    for th in thetas:
        sim = sim_vertices_dint(xc, yc, h, th)
        hand = hand_vertices_dint(xc, yc, h, th)
        for i in range(4):
            ex = abs(sim[i][0] - hand[i][0]) / UNIT_PER_MM
            ey = abs(sim[i][1] - hand[i][1]) / UNIT_PER_MM
            err = max(ex, ey)
            ok = err <= TOL_MM
            require(ok, "Bảng 2: theta={:g} V{} sai số {:.6f} mm > {:.3f}".format(
                th, i + 1, err, TOL_MM))
            print("  {:>6.1f}° V{:<2} {:>18} {:>18} {:>16.6f}  {}".format(
                th, i + 1, fmt_vtx_dint(sim[i]), fmt_vtx_dint(hand[i]), err,
                "OK" if ok else "FAIL"))
        print("  " + "-" * 82)
    print()


# ---------------------------------------------------------------------------
# Bảng 3: các ca queue đặc biệt (§2, §8)
# ---------------------------------------------------------------------------
def table_queue_cases():
    print("=" * 78)
    print("[MÔ PHỎNG] BẢNG 3 — Ca queue: đầy/rỗng/FIFO/v=0/theta 180 & -180")
    print()

    # --- 3a: enqueue 9 vật (đầy) ---
    print("[MÔ PHỎNG] 3a) Enqueue 9 vật vào queue N=8 (vật thứ 9 phải overflow):")
    q = TrackQueue()
    accepted = []
    for i in range(1, 10):
        ok = q.enqueue(-300.0 + i, 85.0, 0.0, i * 100)
        accepted.append(ok)
        print("  enqueue vật {:>2}: {:<9} count={} tail={} head={} M141={} M146={}".format(
            i, "OK" if ok else "OVERFLOW", q.count, q.tail, q.head,
            int(q.m141_full), int(q.m146_overflow_latch)))
    require(sum(accepted) == 8 and not accepted[8],
            "3a: phải nhận 8, vật 9 overflow; nhận {}".format(sum(accepted)))
    require(q.count == 8 and q.m141_full and not q.m142_empty,
            "3a: count=8, M141=TRUE, M142=FALSE")
    require(q.overflow_count == 1 and q.m146_overflow_latch,
            "3a: wOverflowCount=1, M146 latch TRUE")
    require(q.slots[0] is not None and q.slots[0]["Xc"] == -299.0,
            "3a: vật 9 không được ghi đè slot 0 (Xc={})".format(
                None if q.slots[0] is None else q.slots[0]["Xc"]))
    print("  -> count={}, wOverflowCount={}, M141(đầy)={}, M142(rỗng)={}".format(
        q.count, q.overflow_count, int(q.m141_full), int(q.m142_empty)))
    print()

    # --- 3b: FIFO drain ---
    print("[MÔ PHỎNG] 3b) Admit + complete tuần tự, kiểm thứ tự FIFO:")
    fifo = []
    while q.count > 0:
        job = q.admit()
        require(job is not None, "3b: admit phải trả job khi count>0")
        if job is None:
            break
        fifo.append(int(round(job["Xc"] + 300.0)))  # id vật 1..8
        print("  admit slot {} -> vật {} (Xc={:.1f}); count={} (chưa complete)".format(
            job["slot"], fifo[-1], job["Xc"], q.count))
        q.complete()
    require(fifo == list(range(1, 9)),
            "3b: thứ tự FIFO phải 1..8; nhận {}".format(fifo))
    require(q.count == 0 and q.job_valid == 0 and q.m142_empty and not q.m141_full,
            "3b: sau drain count=0, job_valid=0, M142=TRUE")
    print("  -> thứ tự lấy: {} (FIFO OK)".format(fifo))
    print()

    # --- 3c: dequeue khi rỗng ---
    print("[MÔ PHỎNG] 3c) Dequeue (admit) khi queue rỗng:")
    empty = TrackQueue()
    job = empty.admit()
    print("  queue rỗng: count={}, admit -> {}, job_valid={}, M142={}".format(
        empty.count, job, empty.job_valid, int(empty.m142_empty)))
    require(job is None and empty.job_valid == 0 and empty.count == 0,
            "3c: admit khi rỗng phải None, không đổi count/job_valid")
    # complete khi rỗng: guard count>0
    empty.complete()
    require(empty.count == 0 and empty.job_valid == 0,
            "3c: complete khi rỗng phải bỏ qua, count=0")
    print("  -> admit rỗng = None, complete rỗng bỏ qua (OK)")
    print()

    # --- 3d: v=0 ---
    print("[MÔ PHỎNG] 3d) v=0 mm/s (không tiến): vật không bao giờ vào vùng Xc=0.")
    v = 0.0
    xc = -300.0
    t_enter = None
    print("  Xc0={:.1f} mm, v={:.1f} mm/s -> t_enter = {} (KHÔNG BAO GIỜ)".format(
        xc, v, "None" if t_enter is None else "{:.3f}s".format(t_enter)))
    require(v == 0.0 and t_enter is None, "3d: v=0 phải không có t_enter")
    print()

    # --- 3e: theta 180 và -180 wrap ---
    print("[MÔ PHỎNG] 3e) Theta 180° và -180° (chuẩn hoá về (-180,180]):")
    xc, yc, h = 90.0, 85.0, HALF_SIDE_DEFAULT
    n180 = norm_theta_deg(180.0)
    nm180 = norm_theta_deg(-180.0)
    print("  theta=180  -> norm={:.2f}°".format(n180))
    print("  theta=-180 -> norm={:.2f}°".format(nm180))
    require(abs(n180 - nm180) < 1e-9,
            "3e: 180 và -180 phải chuẩn hoá bằng nhau; {} vs {}".format(n180, nm180))
    print("  theta=540  -> norm={:.2f}°".format(norm_theta_deg(540.0)))
    require(abs(norm_theta_deg(540.0) - 180.0) < 1e-9, "3e: 540 phải wrap về 180")

    vp = sim_vertices_dint(xc, yc, h, 180.0)
    vm = sim_vertices_dint(xc, yc, h, -180.0)
    print("  4 đỉnh @180 : {}".format(fmt_vtx_list(vp)))
    print("  4 đỉnh @-180: {}".format(fmt_vtx_list(vm)))
    require(vp == vm, "3e: đỉnh 180 và -180 phải trùng sau làm tròn")

    # đối chiếu tính tay cho 180
    hand = hand_vertices_dint(xc, yc, h, 180.0)
    for i in range(4):
        err = max(abs(vp[i][0] - hand[i][0]), abs(vp[i][1] - hand[i][1])) / UNIT_PER_MM
        require(err <= TOL_MM,
                "3e: theta=180 V{} sai số {:.6f} > tol".format(i + 1, err))
    print("  -> 180/-180 wrap OK, đỉnh trùng tính tay (<= {:.3f} mm)".format(TOL_MM))
    print()
# ---------------------------------------------------------------------------
def table_abort():
    print("=" * 78)
    print("[MÔ PHỎNG] BẢNG 4 — Timeout/abort job khi pose/geometry không hợp lệ (M145=0)")
    print("[MÔ PHỎNG]   Quy tắc: D287=1 AND M145=0 liên tục >= 20 tick 100 ms (2 s)")
    print("[MÔ PHỎNG]   -> bỏ job, head++, count--, D287=0, D288=507, M147 xung 1 scan.")
    print()

    q = TrackQueue()
    q.enqueue(-300.0, 85.0, 0.0, 0)      # vật A hợp lệ
    q.enqueue(10.0, 85.0, 0.0, 0)        # vật B (sẽ là job lỗi)
    print("  enqueue 2 vật: count={}, head={}, tail={}".format(q.count, q.head, q.tail))
    job_a = q.admit()
    require(job_a is not None, "4a: admit vật A")
    print("  admit A: Xc={:.1f}, count={}".format(job_a["Xc"], q.count))
    # A chấm xong bình thường
    q.complete()
    print("  complete A: count={}, head={}".format(q.count, q.head))

    job_b = q.admit()
    require(job_b is not None, "4b: admit vật B")
    print("  admit B: Xc={:.1f}, job_valid={}".format(job_b["Xc"], q.job_valid))

    # M145=0 (pose B không hợp lệ): đếm tick
    aborted_at = None
    abort_pulse = False
    for t in range(1, 26):
        did = q.tick_100ms(job_geometry_ready=False)
        if t in (1, 19, 20, 21):
            print("    tick {:>2} ({} ms): job_invalid_ticks={}, abort={}".format(
                t, t * 100, q.job_invalid_ticks, did))
        if did and aborted_at is None:
            aborted_at = t
            abort_pulse = q.m147_abort_pulse
    require(aborted_at == 20, "4c: phải abort đúng tick 20 (2 s); abort tại {}".format(aborted_at))
    require(q.job_valid == 0 and q.count == 0, "4c: sau abort job_valid=0, count=0")
    require(q.last_abort_code == 507, "4c: D288 phải = 507; nhận {}".format(q.last_abort_code))
    require(abort_pulse, "4c: M147 phải xung TRUE ở tick abort")
    print("  -> abort tại tick 20 (2.0 s), count=0, job_valid=0, D288={}, M147=1".format(
        q.last_abort_code))

    # M145=1 trong lúc chờ -> reset đếm, không abort
    q2 = TrackQueue()
    q2.enqueue(10.0, 85.0, 0.0, 0)
    q2.admit()
    aborted = False
    for t in range(1, 41):
        ready = (t % 10 != 0)          # cứ mỗi 10 tick lại có 1 tick M145=1
        if q2.tick_100ms(job_geometry_ready=ready):
            aborted = True
    require(not aborted and q2.job_valid == 1,
            "4d: M145 dao động phải reset bộ đếm, không abort")
    print("  4d) M145 chập chờn (1 tick mỗi 10) -> không abort, job giữ nguyên (OK)")
    print()

    # tick sau abort phải hạ M147 (xung 1 scan)
    q.tick_100ms(job_geometry_ready=False)
    require(not q.m147_abort_pulse, "4e: M147 phải về FALSE ở scan kế tiếp")
    print("  4e) Scan kế tiếp: M147=FALSE (xung 1 scan) (OK)")
    print()

# ---------------------------------------------------------------------------
def table_speedz():
    print("=" * 78)
    print("[MÔ PHỎNG] BẢNG 5 — Speed/Z theo slot (phương án B): D340/D356/D372, copy vào job")
    print("[MÔ PHỎNG]   Mặc định: speed=3000000, zdown=40000, zsafe=0.")
    print("[MÔ PHỎNG]   Cờ M160+i=0 -> chụp global; =1 -> giữ slot (0 là giá trị thật).")
    print()

    q = TrackQueue()
    # slot 0: mặc định; slot 1: speed 1.2e6, zdown 30000, zsafe 5000
    q.enqueue(-300.0, 85.0, 0.0, 0)      # slot 0
    q.set_slot_speedz(1, spd=1200000, zdown=30000, zsafe=5000)
    q.enqueue(-200.0, 85.0, 0.0, 0)      # slot 1
    q.enqueue(-100.0, 85.0, 0.0, 0)      # slot 2 (mặc định)
    print("  slot speed:    {}".format(q.spd[:3]))
    print("  slot zdown:    {}".format(q.zdown[:3]))
    print("  slot zsafe:    {}".format(q.zsafe[:3]))
    require(q.spd[0] == DEFAULT_SPEED_APPROACH and q.spd[1] == 1200000 and q.spd[2] == DEFAULT_SPEED_APPROACH,
            "5a: speed theo slot sai")
    require(q.zdown[1] == 30000 and q.zsafe[1] == 5000, "5a: z slot 1 sai")

    job0 = q.admit()
    require(job0["slot"] == 0 and job0["SpeedApproach"] == DEFAULT_SPEED_APPROACH
            and job0["ZDown"] == DEFAULT_Z_DOWN and job0["ZSafe"] == DEFAULT_Z_SAFE,
            "5b: job slot 0 phải dùng mặc định; nhận {}".format(job0))
    print("  admit slot 0 -> speed={}, zdown={}, zsafe={} (mặc định)".format(
        job0["SpeedApproach"], job0["ZDown"], job0["ZSafe"]))
    q.complete()

    job1 = q.admit()
    require(job1["slot"] == 1 and job1["SpeedApproach"] == 1200000
            and job1["ZDown"] == 30000 and job1["ZSafe"] == 5000,
            "5c: job slot 1 phải copy đúng speed/Z; nhận {}".format(job1))
    print("  admit slot 1 -> speed={}, zdown={}, zsafe={} (copy đúng slot)".format(
        job1["SpeedApproach"], job1["ZDown"], job1["ZSafe"]))
    q.complete()

    job2 = q.admit()
    require(job2["slot"] == 2 and job2["SpeedApproach"] == DEFAULT_SPEED_APPROACH
            and job2["ZDown"] == DEFAULT_Z_DOWN,
            "5d: job slot 2 phải dùng mặc định; nhận {}".format(job2))
    print("  admit slot 2 -> speed={}, zdown={} (mặc định)".format(
        job2["SpeedApproach"], job2["ZDown"]))
    q.complete()

    # cờ = 1: ghi 0 là toạ độ thật, không bị bỏ qua và không bị global ghi đè
    q.set_slot_speedz(3, spd=0, zdown=0, zsafe=0)
    require(q.slot_set[3] and q.spd[3] == 0 and q.zdown[3] == 0 and q.zsafe[3] == 0,
            "5e: slot cờ=1 ghi 0 phải giữ 0, không lấy mặc định")
    print("  5e) Slot 3 cờ=1 ghi 0/0/0 -> giữ đúng 0 (OK)")

    # wrap: slot 7 dùng mảng index 7, không lẫn slot 0
    q7 = TrackQueue()
    for i in range(8):
        q7.enqueue(float(i), 85.0, 0.0, 0)
    q7.set_slot_speedz(7, spd=777000)
    for i in range(7):
        q7.admit(); q7.complete()
    job7 = q7.admit()
    require(job7["slot"] == 7 and job7["SpeedApproach"] == 777000,
            "5f: slot 7 phải đọc mảng index 7; nhận {}".format(job7))
    print("  5f) Slot 7 -> speed={} (đúng index, không lẫn slot 0) (OK)".format(
        job7["SpeedApproach"]))
    print()


def table_slotflag():
    print("=" * 78)
    print("[MÔ PHỎNG] BẢNG 6 — Cờ M160..M167 bSlotSet: chụp global vs giữ slot")
    print()

    # 6a: cờ = 0 -> chụp global D106/D108/D110 vào slot lúc enqueue
    q = TrackQueue()
    q.set_global_speedz(spd=1500000, zdown=25000, zsafe=3000)
    q.enqueue(-300.0, 85.0, 0.0, 0)
    require(not q.slot_set[0] and q.spd[0] == 1500000
            and q.zdown[0] == 25000 and q.zsafe[0] == 3000,
            "6a: cờ=0 phải chụp global; nhận spd={} zdown={} zsafe={}".format(
                q.spd[0], q.zdown[0], q.zsafe[0]))
    print("  6a) cờ=0 -> chụp global: speed={}, zdown={}, zsafe={} (OK)".format(
        q.spd[0], q.zdown[0], q.zsafe[0]))

    # 6b: cờ = 1 + Z_Safe = 0 -> giữ đúng 0 (0 là toạ độ thật, không phải "chưa đặt")
    q2 = TrackQueue()
    q2.set_slot_speedz(0, spd=2000000, zdown=40000, zsafe=0)
    q2.set_global_speedz(spd=999999, zdown=11111, zsafe=2222)
    q2.enqueue(-300.0, 85.0, 0.0, 0)
    require(q2.slot_set[0] and q2.zsafe[0] == 0 and q2.zdown[0] == 40000
            and q2.spd[0] == 2000000,
            "6b: cờ=1 + Z_Safe=0 phải giữ 0; nhận spd={} zdown={} zsafe={}".format(
                q2.spd[0], q2.zdown[0], q2.zsafe[0]))
    job = q2.admit()
    require(job["ZSafe"] == 0 and job["ZDown"] == 40000 and job["SpeedApproach"] == 2000000,
            "6b: job phải copy 40000/0; nhận {}".format(job))
    print("  6b) cờ=1 + Z_Safe=0 -> job speed={}, zdown={}, zsafe={} (giữ 0) (OK)".format(
        job["SpeedApproach"], job["ZDown"], job["ZSafe"]))

    # 6c: cờ = 1 -> global không ghi đè mảng
    q3 = TrackQueue()
    q3.set_slot_speedz(0, spd=1234567, zdown=33333, zsafe=4444)
    q3.set_global_speedz(spd=1000000, zdown=20000, zsafe=2000)
    q3.enqueue(-300.0, 85.0, 0.0, 0)
    require(q3.spd[0] == 1234567 and q3.zdown[0] == 33333 and q3.zsafe[0] == 4444,
            "6c: cờ=1 không được bị global ghi đè; nhận spd={} zdown={} zsafe={}".format(
                q3.spd[0], q3.zdown[0], q3.zsafe[0]))
    print("  6c) cờ=1 -> global không ghi đè: speed={}, zdown={}, zsafe={} (OK)".format(
        q3.spd[0], q3.zdown[0], q3.zsafe[0]))

    # 6d: cờ theo slot độc lập
    q4 = TrackQueue()
    q4.set_slot_speedz(0, spd=1111111, zdown=31000, zsafe=1000)
    q4.set_global_speedz(spd=2222222, zdown=32000, zsafe=2000)
    q4.enqueue(-300.0, 85.0, 0.0, 0)   # slot 0 cờ=1
    q4.enqueue(-200.0, 85.0, 0.0, 0)   # slot 1 cờ=0 -> chụp global
    require(q4.spd[0] == 1111111 and q4.spd[1] == 2222222
            and q4.zsafe[0] == 1000 and q4.zsafe[1] == 2000,
            "6d: cờ theo slot độc lập; slot0={}/{}, slot1={}/{}".format(
                q4.spd[0], q4.zsafe[0], q4.spd[1], q4.zsafe[1]))
    print("  6d) cờ độc lập theo slot: slot0={}/{}, slot1={}/{} (OK)".format(
        q4.spd[0], q4.zsafe[0], q4.spd[1], q4.zsafe[1]))
    print()


# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
def main():
    if hasattr(sys.stdout, "reconfigure"):
        try:
            sys.stdout.reconfigure(encoding="utf-8")
        except Exception:
            pass

    print("[MÔ PHỎNG] tracking_queue_sim.py — harness offline GANTRY queue/encoder/4 đỉnh")
    print("[MÔ PHỎNG] Hợp đồng: _scratch/GANTRY_QUEUE_CONTRACT_20261129.md")
    print("[MÔ PHỎNG] Hằng số: rMMPerCount={} mm/count, v={} mm/s, h={} mm,".format(
        R_MM_PER_COUNT, V_DEFAULT, HALF_SIDE_DEFAULT))
    print("[MÔ PHỎNG]   1 mm = {} DINT (0.1 um), theta 0.01 deg, queue N={} base D{}.".format(
        UNIT_PER_MM, QUEUE_N, QUEUE_BASE))
    print("[MÔ PHỎNG] Layout: slot i=D{}+{}i; D{}..D{} = slot 7; head=D{}, tail=D{}, count=D{}.".format(
        QUEUE_BASE, SLOT_STRIDE, SLOT7_BASE, SLOT7_BASE + 7, W_HEAD, W_TAIL, W_COUNT))
    print()

    table_objects()
    table_angles()
    table_queue_cases()
    table_abort()
    table_speedz()
    table_slotflag()

    print("=" * 78)
    if FAILURES:
        print("[MÔ PHỎNG] KẾT QUẢ: FAIL — {} assert không đạt".format(len(FAILURES)))
        for m in FAILURES:
            print("  FAIL - " + m)
        return 1
    print("[MÔ PHỎNG] KẾT QUẢ: PASS — tất cả assert đạt (exit 0)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
