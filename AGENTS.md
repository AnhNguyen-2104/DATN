# DATN AML-IPC — Agent operating rules

Scope: C:\Users\aml\Desktop\DATN is the canonical workspace. App\Vision\PlateVision50.csproj is the only actively maintained C# app; START_DATN.cmd uses Release\PlateVision50_V2.dll. TwinCAT is the lower control layer; the physical line consists of one shared conveyor, Gantry glue dispenser + Camera 1, future SCARA tray picker + Camera 2.

Read README.md, PROJECT_INDEX.md, Docs\TAG_MATRIX.md and Docs\PLC_README_ESTOP.md BEFORE changing code. When inspecting PLC\TwinCAT_Original_20261015, read its own AGENTS.md first. Its historic D:\VC contract paths might be absent on AML-IPC; do not claim to have read missing files.

Safety: no ADS/MC writes, PLC activation/download, TwinCAT Run/Stop, servo motion, robot start, E-stop manipulation, IO tests, physical camera reconfiguration, or real equipment actuation as part of development/testing. UI code for an operator-confirmed shared conveyor is permitted but MUST remain disarmed, fail closed on ADS errors/stale data, and never treat software feedback as certified safety.

Never permanently delete or force-move other projects or live TwinCAT directories. Legacy archive relocation is already completed and documented; do not repeat. If cleanup targets are access-denied or in use, record them and defer. No fake SCARA connected state, PLC tags or camera measurements. Preserve existing camera/track-ID overlays and video-only/no-encoder behavior.

Before each write make a restorable backup; record checkpoint/log and changed paths under Docs. Build/test C# offline, output to a versioned release-candidate directory, do not overwrite active Release. Summarize verified changes, test results and pending commissioning prerequisites.

## Active source location 2026-10-20 (user update)
The user moved the currently edited Git project to C:\Users\aml\orca\DATN. This overrides the older Desktop\DATN workspace path above for all current Orca / VS / ChatGPT source edits. All existing safety and backup rules remain binding. Preserve files in Desktop\DATN as historical reference only; do not propagate changes there automatically.

## 2026-11-29 — Owner-authorized live work (scoped override)

The owner authorized direct work on the live GX Works2 projects and PLC testing. Within a task that explicitly names it, an agent MAY:

1. Edit the open GX Works2 project directly (POU body, labels, parameters) after a restorable backup and recording SHA-256 of `_hdb` and `.gxw` before/after.
2. Run Build / Rebuild All. Continue only on 0 errors; record warnings.
3. Write to the PLC and run functional tests only with a live slot granted by Master-DATN, an operator present at the machine, the work area clear, and a functional E-Stop verified.
4. Test functionality against the acceptance criteria of the task/spec, not by visual impression.

Hard limits (never): bypass/force E-Stop, STO/FSoE or safety parameters; move J3/J4 before drives are installed; download, start motion or touch IO without a granted live slot; run two live sessions at once; let two agents write the same GX project or the same files.

Single-writer areas, live-slot protocol and the known `M120..M123` cross-project collision are defined in `Docs/BOT_COORDINATION.md`. The read-only clause above remains the default for any task that does not name a live scope.
