# INTEGRATION-EXP00-A — Consolidação das Frentes Flight Lab e Academy

**Data:** 2026-12-09  
**Branch integrada:** `experiment/worlds-exp00-a`  
**Commits-base reunidos:**
- `main`: `6628b9e` (`feat(flight-lab): add procedural audio and Co-Pilot telemetry sync (ACADEMY-EXP00-E)`)
- `experiment/academy-exp00-a`: `b911d93` (`feat(academy): add live Co-Pilot telemetry map, remote controls, and Web Audio cues (ACADEMY-EXP00-E)`)
- Merge revisado (`--no-ff`): `09342db`

## Hipótese e Escopo

Reunir em um único checkout/branch executável todas as entregas existentes do **Flight Lab** (`main`, incluindo Game 3D, Co-Pilot sync e áudio procedural), da **Bridge RC 2 / Launcher** (`gui/`, `tools/`) e do **Portal Academy** (`academy/`, `EXP00-A..E`), sem alterar as duas worktrees anteriores e validando a regressão completa no diretório unificado.

## Ambiente e Mudanças

- **Runtime local observado:** `Python 3.14.10`, `Godot 4.7.2.stable.official.ed1daf0bf` (`gl_compatibility`).
- **Mudanças adicionadas neste experimento:**
  - Merge limpo de `experiment/academy-exp00-a` sobre `main` em worktree dedicada (`/run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS`).
  - Criação de `academy/test_integration.py` validando presença unificada dos módulos (`academy/`, `flight_lab/`, `gui/`, `tools/`) e ciclo loopback HTTP completo (`/health`, `/api/flight-state`, `/api/telemetry`, 4 modos, `launch_mission` e `copilot_cmd`).

## Comandos Executados e Resultados

1. **Testes Academy + Integração (`PASS`):**
   ```bash
   python3 -m unittest discover -s academy -t . -v
   ```
   Saída: `Ran 15 tests in 8.149s` — `OK`.
2. **Smoke Test Headless Flight Lab (`PASS`):**
   ```bash
   godot --headless --path flight_lab --rendering-method gl_compatibility -- --smoke-test
   ```
   Saída: exit `0`, imprimindo `FLIGHT_SMOKE_READY`, `FLIGHT_EXP00_B_READY`, `FLIGHT_RC2_FULL_READY`, `FLIGHT_OPS_CHALLENGES_READY`, `FLIGHT_ACADEMY_SYNC_READY`, `FLIGHT_GAME_MODE_READY`, `FLIGHT_COPILOT_READY` e `FLIGHT_AUDIO_READY` (em modo `--smoke-test` o polling HTTP ao Academy é intencionalmente desabilitado).
3. **Testes Bridge RC 2 e Launcher (`PASS`):**
   ```bash
   toolbox run -c dji-rc2 python3 -m unittest discover -s gui -t . -v
   ```
   Saída: `Ran 16 tests in 3.144s` — `OK`.
4. **Sonda CLI real em porta efêmera (`18796`) + `git diff --check` (`PASS`):**
   `python3 -m academy --db <tmp> --port 18796 --mode demo` respondeu `200 OK` em `/health` (`"version": "ACADEMY-EXP00-E"`, `"operation_mode": "demo"`) e `/api/flight-state` (`"scenario": "INSPECAO_FOTO"`).

## Classificação de Maturidade

- **Status atual:** `implementado` e `validado integrado` em loopback (`Academy + Bridge + Flight Lab no mesmo checkout`).
- **Pronto para o evento (`EVENT_READY`):** **`false`** — os novos mundos (`ARENA`, `PAMPA`, `FARM`), o carregador `world_loader.gd`, o contrato v2 com UUID/ACK e a captura de câmera embarcada sem HUD ainda serão entregues nos próximos experimentos (`WORLDS-EXP00-A..D`, `SESSION-EXP00-A`, `EVENT-EXP00-A`).

## Limitações Conhecidas Nesta Base

- Apenas o campo experimental único procedural (`visual_world.gd`) existe nesta fase; as pistas do modo Game compartilham os 5 anéis fixos em `game_mode.gd`.
- A troca de modo/cenário via `_sync_academy()` ainda aplica imediatamente sem bloqueio `deferred` em voo.
- `_capture_photo()` captura o viewport principal inteiro (com HUD/câmera externa), e `REC` grava apenas metadados `.json` de clipe (sem arquivo de vídeo decodificável).
- `SIS-IDENTITY` permanece fora de escopo; perfis locais são estritamente fictícios.

## Próximo Experimento

- **`WORLDS-EXP00-A`:** fonte única de catálogos (`flight_lab/catalog/worlds.json` e `experiences.json`), contratos em `contracts/`, adaptador `LEGACY`, `world_loader.gd` + `WorldRoot`, `GET /api/worlds` e evolução retrocompatível `contract_version: 2` com `command_id`/`session_id` e bloqueio seguro contra troca em voo (`deferred`).
