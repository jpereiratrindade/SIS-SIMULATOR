# WORLDS-EXP00-C — Horizontes do Pampa (`PAMPA`) e Câmera Embarcada (`M01`)

**Data:** 2026-12-09  
**Branch/Worktree:** `experiment/worlds-exp00-a` (`SIS-SIMULATOR-WORLDS`)  
**Escopo:** Implementação do mundo `PAMPA` (`400x400 m`), câmera embarcada dedicada sem HUD (`onboard_camera.gd`) e metadados com integridade SHA-256. `PAMPA-GAME-001` e `SIS-IDENTITY` permanecem fora da lista jogável até `GAME-EXP01-A`.

---

## 1. Alterações implementadas

### 1.1 Câmera embarcada dedicada ([onboard_camera.gd](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS/flight_lab/onboard_camera.gd))
- `SubViewport` dedicado (`1280x720`, `UPDATE_DISABLED` com disparo sob demanda `UPDATE_ONCE`, sem HUD nem câmera externa).
- `sync_pose(drone_pos, heading, gimbal_deg, zoom_factor)` acompanha exatamente pose do drone, ângulo do gimbal e FOV do zoom.
- `estimate_ground_footprint(...)` calcula largura/altura da pegada no terreno e GSD estimado (`simulated_nadir_not_orthomosaic`) quando `gimbal_deg <= -75°`.
- `capture_to_disk(...)` grava PNG sem HUD e JSON completo em `Pictures/SIS-SIMULATOR/sessions/<session_id>/` com `sha256`, `world_id`, `world_revision`, `experience_id`, `gimbal_deg`, `fov_deg` e timestamp UTC ISO 8601.

### 1.2 Mundo `PAMPA` ([world.gd](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS/flight_lab/worlds/pampa/world.gd))
- Terreno plano navegável `400x400 m` com tons de verde-oliva/palha e estrada de terra batida.
- **Vegetação em `MultiMeshInstance3D`:** 450 tufos herbáceos instanciados sem nós físicos individuais.
- **Dois potreiros** com cercas descontínuas com abertura de porteira e obstáculos registrados em `ops.obstacles`.
- **Açude não pousável:** espelho d'água em `(-42, 0, -54)` com `radius = 14.5 m` registrado em `no_land_zones` com alerta automático caso o drone pouse sobre a água.
- **Três referências de orientação:** Capão arbóreo `(56, 0, -70)`, Galpão campeiro `(-56, 0, -24)` e Bebedouro `(22, 0, -46)`.
- **17 bovinos low-poly** com IDs estáveis `bovine_001`..`bovine_017`, com destaque para `bovine_017` em `(34, 0, -56)` (pelagem escura e marca branca).

### 1.3 Integração Flight Lab, Catálogo e Academy
- [world_loader.gd](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS/flight_lab/world_loader.gd) registra `PAMPA`.
- [worlds.json](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS/flight_lab/catalog/worlds.json) e [experiences.json](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS/flight_lab/catalog/experiences.json): `PAMPA` e `PAMPA-DEMO-001` promovidos para `ready`; `PAMPA-GAME-001` mantido em `planned` até `GAME-EXP01-A`.
- Versão atualizada para `WORLDS-EXP00-C` em [store.py](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS/academy/store.py) e [server.py](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS/academy/server.py).

---

## 2. Verificação executada
- `python3 -m unittest discover -s academy -t . -v`
- `godot --headless --path flight_lab --rendering-method gl_compatibility -- --smoke-test` (`FLIGHT_WORLDS_EXP00_C_READY`)
- `toolbox run -c dji-rc2 python3 -m unittest discover -s gui -t . -v`
- `git diff --check`
