# WORLDS-EXP00-A — Catálogo Compartilhado, Contrato v2 e WorldLoader

**Data:** 2026-12-09  
**Branch:** `experiment/worlds-exp00-a`  
**Commit-base:** `c7492a4` (`INTEGRATION-EXP00-A`)

## Hipótese e Escopo

Separar claramente **World** (geometria, Home, obstáculos, limites) de **Scenario**, **Mission**, **Experience** e **Session** por meio de uma fonte única de catálogo consumida tanto pelo Godot quanto pelo Academy, evoluindo `GET /api/flight-state` com retrocompatibilidade (`contract_version: 2`, `command_id`, `session_id`, `world_id`, `experience_id`) e garantindo troca atômica e segura apenas com o drone em solo e desarmado.

## Entregas Implementadas

- **Fonte única de catálogo e contratos JSON (`flight_lab/catalog/`, `contracts/`):**
  - `flight_lab/catalog/worlds.json`: `LEGACY` (`ready`), `ARENA` (`experimental`), `PAMPA` (`planned`) e `FARM` (`planned`).
  - `flight_lab/catalog/experiences.json`: 6 experiências mapeadas e validadas contra capacidades de cada mundo.
  - `contracts/worlds.schema.json`, `contracts/experiences.schema.json`, `contracts/flight_state_v2.example.json`.
- **Validação e API no Academy (`academy/worlds.py`, `academy/store.py`, `academy/server.py`, `academy/views.py`):**
  - `academy/worlds.py` valida IDs únicos, bloqueio de colisão com cenários legados, paths restritos (`res://worlds/...` sem `..`), números finitos e coerência `world_revision`/capacidades.
  - `GET /api/worlds` publica o catálogo validado; `/worlds` exibe Biblioteca de Mundos e Catálogo de Experiências marcando explicitamente `PAMPA`/`FARM` como **Planejado / Indisponível** (bloqueados no backend com HTTP `400`).
  - `_set_flight_mission` persiste `command_id` e `session_id` (UUID4) antes de publicar e preserva todos os campos legados em `GET /api/flight-state`.
- **Carregador e Mundos no Flight Lab (`flight_lab/world_loader.gd`, `flight_lab/worlds/`):**
  - `worlds/legacy/world.gd`: adaptador do ambiente procedural original sem alterar `visual_world.gd`.
  - `worlds/arena/world.gd`: `SISTER Arena` (`100×100 m`) limpa, sinalizada e com 4 torres de perímetro.
  - `world_loader.gd`: allowlist interna, `WorldRoot` dedicado, limpeza síncrona de nós entre trocas e bloqueio explícito para `--scene`.
  - `main.gd` e `pro_hud.gd`: deduplicação por `command_id`, adiamento (`deferred`) com banner no HUD quando solicitado em voo/armado e aplicação automática após pouso e desarme.

## Comandos Executados e Resultados

1. **Testes Academy + Integração + Worlds (`PASS` — 17 testes):**
   ```bash
   python3 -m unittest discover -s academy -t . -v
   ```
   Saída: `Ran 17 tests in 9.184s` — `OK` (`W01`, `W05`, `C01`, `C02`, `S02` + suítes anteriores).
2. **Smoke Test Headless Godot (`PASS`):**
   ```bash
   godot --headless --path flight_lab --rendering-method gl_compatibility -- --smoke-test
   ```
   Saída: exit `0`, imprimindo `FLIGHT_SMOKE_READY`, `FLIGHT_EXP00_B_READY`, `FLIGHT_RC2_FULL_READY`, `FLIGHT_OPS_CHALLENGES_READY`, `FLIGHT_ACADEMY_SYNC_READY`, `FLIGHT_GAME_MODE_READY`, `FLIGHT_COPILOT_READY`, `FLIGHT_AUDIO_READY` e `FLIGHT_WORLDS_EXP00_A_READY` (cobrindo `W03` com 20 trocas `LEGACY <-> ARENA`, `W04` `deferred` em voo e `C02` deduplicação por `command_id`).
3. **Testes Bridge RC 2 e Launcher (`PASS` — 16 testes):**
   ```bash
   toolbox run -c dji-rc2 python3 -m unittest discover -s gui -t . -v
   ```
   Saída: `Ran 16 tests in 3.147s` — `OK`.
4. **`git diff --check`:** sem alertas de espaço em branco.

## Limitações Conhecidas

- `PAMPA` e `FARM` seguem marcados como `planned` (bloqueados na UI e na API/loader) até `WORLDS-EXP00-C` e `WORLDS-EXP00-D`.
- Circuitos Game em `ARENA` (`WORLDS-EXP00-B`), captura em câmera embarcada dedicada sem HUD (`WORLDS-EXP00-C`) e `POST /api/flight-ack` / `POST /api/flight-result` (`SESSION-EXP00-A`) ainda serão implementados nos próximos experimentos.
- `EVENT_READY=false`.

## Próximo Experimento

- **`WORLDS-EXP00-B` (`ARENA` parametrizada):** layouts independentes em dados (5 anéis, slalom 7 anéis, circuito com vento), interseção segmento–plano dos portais (`G01`) e sinalização numérica/visual nos anéis.
