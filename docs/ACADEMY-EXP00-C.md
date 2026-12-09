# ACADEMY-EXP00-C — Sincronização ao vivo Academy → Flight Lab

Versão do módulo: `0.1.0-alpha.1` (evolução sobre `ACADEMY-EXP00-B`).

## Objetivo

Conectar os portais locais independentes (**Academy** em `127.0.0.1:8796` e **Flight Lab** Godot) via contrato HTTP loopback somente leitura no cliente, fazendo com que a escolha de **Modo de operação (`Demonstração` / `Local`)** e o acionamento de missões no Academy se manifestem imediatamente no ambiente de voo e no HUD do simulador.

## Arquitetura da integração

- **Endpoint do Academy (`academy/server.py`, `academy/store.py`):**
  - `GET /api/flight-state` retorna JSON contendo `version`, `operation_mode`, `operation_mode_label`, `command_seq`, `scenario`, `mission_title`, `mission_goal`, `course_title` e `student_alias`.
  - Sempre que o usuário alterna para `Demonstração` (barra lateral, `Administração` ou `--mode demo`), o Academy ativa o cenário demonstrativo (`INSPECAO_FOTO`) com perfil `Piloto Demo 01` e incrementa `command_seq`.
  - Botões **"Enviar ao Flight Lab"** / **"Iniciar no Flight Lab"** (`POST /action` com `action=launch_mission`) no Dashboard, na Área do Aluno e em Missões disparam qualquer dos 6 cenários operacionais do simulador.
- **Cliente no Flight Lab (`flight_lab/academy_sync.gd`, `flight_lab/main.gd`, `flight_lab/pro_hud.gd`, `flight_lab/touch_controls.gd`):**
  - `AcademySync` consulta `http://127.0.0.1:8796/api/flight-state` a cada `0.4s` (timeout `0.3s`). Se o Academy não estiver rodando, permanece silenciosamente offline sem impactar o simulador.
  - Ao detectar alteração em `command_seq`, o Flight Lab aplica o cenário selecionado, exibe toast no centro da tela e destaca na barra superior (`FLIGHT LAB • CENÁRIO • ACADEMY: DEMONSTRAÇÃO/LOCAL`) e no card lateral esquerdo o modo ativo, curso, perfil fictício e objetivo pedagógico.

## Limites mantidos

- Loopback estrito (`127.0.0.1`), validação de `Host`, `Origin` (compatível com `Referrer-Policy: same-origin` + `Sec-Fetch-Site: same-origin`) e CSRF.
- Nenhuma dependência externa adicionada ao Python.
- `SIS-IDENTITY` segue fora do escopo atual (sem autenticação real nem validação automática de telemetria).

## Validação

```sh
python3 -m unittest discover -s academy -t . -v
godot --headless --path flight_lab --rendering-method gl_compatibility -- --smoke-test
toolbox run -c dji-rc2 python3 -m unittest discover -s gui -t . -v
```
