# SESSION-EXP00-A — Sessões, ACK/Result, Idempotência e Migração SQLite

**Data:** 2026-12-09  
**Branch/Worktree:** `experiment/worlds-exp00-a` (`SIS-SIMULATOR-WORLDS`)  
**Escopo:** Persistência SQLite versionada (`PRAGMA user_version = 2`), máquina de estados de sessão (`requested → deferred → ready → running → completed|timed_out|aborted|failed → archived`), endpoints locais protegidos por token de serviço (`POST /api/flight-ack`, `POST /api/flight-result`), e sincronização idempotente no Flight Lab.

---

## 1. Alterações implementadas

### 1.1 Migração SQLite e Persistência ([store.py](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS/academy/store.py))
- `PRAGMA user_version = 2` adiciona de forma não destrutiva e idempotente as tabelas `flight_sessions`, `flight_results`, `flight_evidence` e `game_scores`.
- `record_flight_ack` valida `session_id`, `command_id` e transições válidas sem regredir sessões terminais.
- `record_flight_result` garante idempotência estrita (`G04` — segunda submissão para o mesmo `session_id` retorna `duplicate` sem duplicar linhas), sanitiza `rel_path` (`S02` — sem traversal) e grava `provenance = "simulated"`.

### 1.2 Endpoints e Token Local ([server.py](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS/academy/server.py), [views.py](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS/academy/views.py))
- Token de serviço local salvo em `<db>.service_token` (`chmod 0600`) ou `SIS_ACADEMY_SERVICE_TOKEN` — nunca exposto em HTML, `/health` ou JS (`S01`).
- Rotas `POST /api/flight-ack`, `POST /api/flight-result`, `GET /api/sessions` e `GET /sessions.json`.
- `/worlds` exibe estado de ACK do Flight Lab e `/reports` mostra histórico recente de sessões e link de exportação `/sessions.json`.

### 1.3 Flight Lab ([academy_sync.gd](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS/flight_lab/academy_sync.gd), [main.gd](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS/flight_lab/main.gd))
- Deduplicação persistente de `command_id` (`C02`/`C03` — reconexão não reseta voo/pontuação).
- Emissão de ACK (`deferred`, `loaded`, `rejected`, `running`) e submissão única de resultado (`completed`, `timed_out`, `aborted`).

---

## 2. Verificação executada
- `python3 -m unittest discover -s academy -t . -v` (inclui [test_sessions.py](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR-WORLDS/academy/test_sessions.py))
- `godot --headless --path flight_lab --rendering-method gl_compatibility -- --smoke-test` (`FLIGHT_SESSION_EXP00_A_READY`)
- `toolbox run -c dji-rc2 python3 -m unittest discover -s gui -t . -v`
- `git diff --check`
