# SIS-SIMULATOR — Changelog

## v0.2.0-rc.1 — 2026-12-11

### Pre-exhibition & Game Audio
- Procedural *Retro-Flight Soft Arcade Lounge* background music in Game Mode (`SoundFX` 100% procedural WAV loop, zero external assets, auto-ducking in flight/fanfare, countdown energy lift, independent `Shift+L` / Lobby / `F8` toggle persisted in `operation_env.json`).
- Polyphonic 4-voice SFX pool preventing sound cuts (`photo` + `photo_bonus`, `touchdown`, `all_rings_done`, streak pitch progression, UI navigation clicks `ui_move`/`ui_back`/`mode_switch`).
- Fixed `PAMPA` / `FARM` mission `elapsed_s` reporting, valid photo count, countdown ticks, and mission-specific Results breakdown.
- Fixed Hall of Fame checkpoint clamping for circuits with >5 checkpoints (`ARENA-GAME-002`) and added World tag column (`LEGACY`, `ARENA`, `PAMPA`, `FARM`).
- Enabled `L` / `Shift+L` / `F6` audio controls inside Game modals, prevented duplicate `GAME (F4)` pill during `mission_rt`, and eliminated `academy_sync` orphan node leaks in smoke tests.

### Platform & Gameplay Milestones (since v0.1.0-alpha.1)
- Local Academy portal (`academy/`, `:8796`) with SQLite v2 session state machine (`ACK`/`result`/idempotency) and Co-Pilot live telemetry.
- Four selectable worlds (`LEGACY`, `ARENA`, `PAMPA`, `FARM`) with HUD-free onboard SubViewport photo capture, SHA-256 evidence, and target framing/occlusion verification (`GAME-EXP01-A`).
- Classic Arcade Game Mode UI with 6 pilot avatars and persistent Top 10 Hall of Fame.
- Single-command `sis-simulator` launcher opening Game Mode by default with HDMI audio routing.
- Parallel operation (`FLIGHT-EXP01-A`, `F8` Environment UI) and mouse-free DJI RC 2 Quick Menu (`F9`), Game UI navigation, Stick-Up/Down arming, and Shutter/CSC confirmation.

## v0.1.0-alpha.1 — 2026-12-08

### FLIGHT-EXP00-A

- Initial Godot flight simulation environment.
- DJI RC 2 physical controller integration.
- Linux virtual joystick bridge.
- HTTP telemetry and controller monitoring.
- Basic stabilized flight dynamics.
- Keyboard flight controls.
- Experimental Paralaxe GLB import.

### FLIGHT-EXP00-B

- Professional flight HUD.
- Independent RC 2 input monitor.
- Refined procedural drone geometry.
- Animated propellers.
- Improved procedural environment.
- Redesigned helipad.
- Enhanced lighting and shadows.
- External, FPV, VLOS and orbital cameras.
- Real-time telemetry and connection diagnostics.

### Validation environment

- Fedora Silverblue 44.
- AMD Ryzen 9 7950X.
- AMD Radeon RX 7900 XTX.
- Godot 4.7.2 Stable.
- Blender 5.3.1.
- Vulkan 1.4.354 Forward+.
- DJI RC 2 USB controller.
- Controller acquisition observed at 99.4 Hz.
- Interactive rendering observed at 60 FPS.

### Experimental limitations

- Simplified flight dynamics.
- No validated DJI-specific aerodynamic model.
- No validated terrain collision model.
- Paralaxe real-world scene integration pending validation.
