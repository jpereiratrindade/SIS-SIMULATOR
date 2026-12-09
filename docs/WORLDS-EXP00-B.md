# WORLDS-EXP00-B — SISTER Arena parametrizada e circuitos 3D de precisão

**Data:** 2026-12-09  
**Branch/Worktree:** `experiment/worlds-exp00-a` (`SIS-SIMULATOR-WORLDS`)  
**Escopo:** Parametrização em dados da `SISTER Arena` (`ARENA`), circuitos 3D distintos para `game` e `course`, detecção geométrica por interseção segmento–plano (`G01`) e comportamento seguro em timeout (`G02`). `SIS-IDENTITY` permanece fora de escopo.

---

## 1. Alterações implementadas

### 1.1 Catálogo único e validação (`flight_lab/catalog/`, `contracts/`, `academy/worlds.py`)
- **`flight_lab/catalog/worlds.json`:** mundo `ARENA` promovido para `status: "ready"`, adicionando capability `"checkpoints"` a `LEGACY` e `ARENA`.
- **`flight_lab/catalog/experiences.json`:** adicionados `checkpoints` explícitos e `environment` nas experiências jogáveis:
  - `LEGACY-GAME-001` (5 anéis originais, 120s, brisa nível 1)
  - `ARENA-DEMO-001` (`status: "ready"`, voo livre na pista `100x100 m`)
  - `ARENA-GAME-001` ("SISTER Arena · Piloto de precisão", 5 portais, 120s, vento calmo `0`)
  - `ARENA-GAME-002` ("SISTER Arena · Slalom 3D", 7 portais, 150s, brisa `1`)
  - `ARENA-GAME-003` ("SISTER Arena · Circuito com vento", 5 portais, 150s, vento moderado `2`)
  - `ARENA-COURSE-001` ("SISTER Arena · Coordenação e trajetória", 4 portais, `duration_s: 0` sem limite de tempo)
- **`contracts/experiences.schema.json` & `academy/worlds.py`:** validação estrita de `environment` (`wind_level` `0..3`, `gnss_enabled` booleano) e `checkpoints` (`pos` finito dentro de `world.bounds_m` com altura mínima `>= 1.5 m`, `rot_y` finito, `radius` em `[1.2, 5.0]`).

### 1.2 Backend e Portal Academy (`academy/store.py`, `academy/server.py`, `academy/views.py`)
- Versão atualizada para `"WORLDS-EXP00-B"` em `/health` e `/api/flight-state`.
- `_set_flight_mission(...)` preserva `duration_s == 0` para experiências de curso sem cronômetro regressivo (`ARENA-COURSE-001`).
- `/game` (`views.render_game`) lista dinamicamente as experiências parametrizadas jogáveis do catálogo (`ARENA-GAME-001`, `ARENA-GAME-002`, `ARENA-GAME-003`, `LEGACY-GAME-001`) lançando `launch_experience`, mantendo a seção de circuitos clássicos legados intacta.

### 1.3 Flight Lab parametrizado (`flight_lab/game_mode.gd`, `flight_lab/main.gd`, `flight_lab/pro_hud.gd`)
- **`game_mode.gd`:**
  - Carrega `res://catalog/experiences.json` e reconstrói os anéis 3D (`_rebuild_rings()`) com limpeza síncrona (`remove_child` + `free()`).
  - Indicadores visuais além da cor: `Label3D` billboard sobre cada portal exibindo estado e número (`▶ #N` ativo, `#N` pendente, `✓ #N` concluído).
  - **Interseção segmento–plano (`G01`):** `_prev_pos -> drone_pos` valida cruzamento do plano do próximo anel dentro de `radius`; o primeiro frame após reset nunca pontua, nem passagem lateral externa, nem pairado paralelo ou fora de ordem.
  - **Timeout (`G02`):** ao zerar o cronômetro, congela pontuação (`finished = true`, `timed_out = true`) mantendo motores armados e controle total para pouso seguro.
  - **`validate_clearance(obstacles)`:** confirma ausência de interseção entre os anéis carregados e obstáculos físicos (`cylinder` / `box`).
- **`main.gd` & `pro_hud.gd`:** aplicam `environment` da experiência (`wind_level` e `gnss_enabled`), propagam `experience_id` no HUD e telemetria e exibem modo curso sem limite (`SEM LIMITE`) ou banner seguro em timeout.

---

## 2. Verificação executada

1. `python3 -m unittest discover -s academy -t . -v`
2. `godot --headless --path flight_lab --rendering-method gl_compatibility -- --smoke-test` (verifica `G01`, `G02`, 3 layouts distintos da `ARENA`, `ARENA-COURSE-001` e clearance -> `FLIGHT_WORLDS_EXP00_B_READY`)
3. `toolbox run -c dji-rc2 python3 -m unittest discover -s gui -t . -v`
4. `git diff --check`

---

## 3. Riscos residuais
- O circuito visual completo com o joystick físico DJI RC 2 e janela gráfica 3D interativa depende de execução manual pelo operador em sessão gráfica (`sis-simulator`).
