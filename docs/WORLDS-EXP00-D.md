# WORLDS-EXP00-D — Fazenda Experimental (`FARM`) e Captura Nadiral

**Data:** 2026-12-09  
**Branch/Worktree:** `experiment/worlds-exp00-a` (`SIS-SIMULATOR-WORLDS`)  
**Escopo:** Implementação completa do mundo `FARM` (`400x400 m`) com 6 parcelas agrícolas identificáveis (`plot_01`..`plot_06`), infraestrutura rural, estimação de pegada/GSD nadiral em `onboard_camera.gd` e liberação de `FARM-DEMO-001` e `FARM-COURSE-001`. `SIS-IDENTITY` e integração SIS-PHOTOGRAMMETRY/PARALAXE permanecem fora de escopo.

---

## 1. Alterações implementadas

### 1.1 Mundo `FARM` ([world.gd](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS/flight_lab/worlds/farm/world.gd))
- Terreno plano rural `400x400 m`, heliponto limpo na origem e caminhos de serviço contrastantes.
- **6 parcelas agrícolas retangulares (`24x32 m`, `plot_01`..`plot_06`):** tratamentos visuais distintos (milho irrigado, soja cobertura, pastagem nativa, preparo mínimo, trigo ciclo curto e consórcio forrageiro) renderizados via `MultiMeshInstance3D` com estacas de canto e polígonos/dimensões conhecidos em `plots`.
- **Infraestrutura rural sintética:** galpão de máquinas `(-64, 0, -24)`, mangueira `(64, 0, -24)` com porteira, torre meteorológica de `10 m` `(56, 0, -68)` e dois potreiros laterais, todos registrados em `ops.obstacles`.

### 1.2 Integração, Catálogo e Captura Nadiral
- [world_loader.gd](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS/flight_lab/world_loader.gd) registra `FARM`.
- [onboard_camera.gd](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS/flight_lab/onboard_camera.gd): quando `gimbal_deg <= -75°`, estima largura/altura da pegada no terreno, `gsd_cm_px` e `covered_plots` (`simulated_nadir_not_orthomosaic`).
- [worlds.json](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS/flight_lab/catalog/worlds.json) e [experiences.json](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS/flight_lab/catalog/experiences.json): `FARM`, `FARM-DEMO-001` e `FARM-COURSE-001` promovidos para `ready`. Todos os 4 mundos P0/base (`LEGACY`, `ARENA`, `PAMPA`, `FARM`) passam a aparecer selecionáveis em `/worlds`.
- Versão atualizada para `WORLDS-EXP00-D` em [store.py](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS/academy/store.py) e [server.py](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS/academy/server.py).

---

## 2. Verificação executada
- `python3 -m unittest discover -s academy -t . -v`
- `godot --headless --path flight_lab --rendering-method gl_compatibility -- --smoke-test` (verifica `FARM`, `plot_02` sob captura nadiral e **20 trocas consecutivas entre os 4 mundos** sem vazamento -> `FLIGHT_WORLDS_EXP00_D_READY`)
- `toolbox run -c dji-rc2 python3 -m unittest discover -s gui -t . -v`
- `git diff --check`
