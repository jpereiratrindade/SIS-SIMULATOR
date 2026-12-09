# GAME-EXP01-A — Missões de busca/foto (`G03`) e Ranking local por revisão

**Data:** 2026-12-09  
**Branch/Worktree:** `experiment/worlds-exp00-a` (`SIS-SIMULATOR-WORLDS`)  
**Escopo:** Runtime dedicado para missões baseadas em objetivos de alvo e fotografia com verificação geométrica e de oclusão (`PAMPA-GAME-001` "Cadê o boi?" e `FARM-GAME-001` "Olhar de pesquisador"), e ranking local opt-in isolado por `(experience_id, experience_revision, assist_profile)`.

---

## 1. Alterações implementadas

### 1.1 Runtime de busca e validação por câmera ([mission_runtime.gd](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS/flight_lab/mission_runtime.gd))
- Separado do circuito de anéis ([game_mode.gd](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS/flight_lab/game_mode.gd)) para não misturar regras de pontuação.
- **Verificação real de enquadramento e oclusão (`G03`):**
  - Distância válida, alvo à frente da câmera (`local_p.z < -0.5`), projeção angular dentro do quadro útil (`|nx|, |ny| <= 0.85` no aspect `1280×720`) e ray-marching contra `ops.obstacles` (`box` e `cylinder`).
  - Fotos aleatórias, fora de enquadramento, atrás da câmera, ocluídas ou repetidas sobre alvo já registrado retornam `awarded = 0` (`never double-score`).
- Timeout congela pontuação sem cortar controle (`G02`). Medalhas calibradas à pontuação máxima da missão (`>=90% OURO`, `>=65% PRATA`, `>=35% BRONZE`).

### 1.2 Catálogo e Portal Academy (`/game`)
- [worlds.json](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS/flight_lab/catalog/worlds.json): adicionadas capabilities `"photo_validation"` e `"landing_event"` a `PAMPA` e `FARM`.
- [experiences.json](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS/flight_lab/catalog/experiences.json): `PAMPA-GAME-001` promovida para `ready`; adicionada `FARM-GAME-001` ("Olhar de pesquisador", 3 parcelas + pouso, `ready`).
- [views.py](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS/academy/views.py) e [store.py](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS/academy/store.py): suporte a apelido opt-in (`pilot_alias`) ao iniciar partida e exibição de **Ranking local por experiência e revisão (opt-in)** agrupado por `(experience_id, rev, assist_profile)`.

---

## 2. Verificação executada
- `python3 -m unittest discover -s academy -t . -v`
- `godot --headless --path flight_lab --rendering-method gl_compatibility -- --smoke-test` (verifica `G03` em `PAMPA-GAME-001`: foto longe -> 0, foto ocluída pelo Galpão Campeiro -> `occluded`, foto enquadrada -> +300 locate / +400 photo, repetida -> 0, pouso -> 1000 OURO; e ativação `FARM-GAME-001` -> `FLIGHT_GAME_EXP01_A_READY`)
- `toolbox run -c dji-rc2 python3 -m unittest discover -s gui -t . -v`
- `git diff --check`
