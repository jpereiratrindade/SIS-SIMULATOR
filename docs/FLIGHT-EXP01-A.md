# FLIGHT-EXP01-A — Operação paralela e independência de dispositivos

**Data:** 2026-12-10  
**Commit de origem:** `239a747` (`main`)  
**Ambiente alvo:** Fedora Silverblue / GNOME / Wayland  

---

## 1. Diagnóstico técnico inicial

Na revisão de `239a747`, identificou-se que [main.gd](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR/flight_lab/main.gd) acoplava diretamente a perda de foco da janela do Godot ao corte de armamento do drone:

- Mesmo com a bridge Python (`http://127.0.0.1:8795/api/state`) entregando pacotes frescos do **DJI RC 2**, perder o foco (clicar no navegador, terminal ou Academy) desarmava os motores e interrompia o RTH.
- Os atalhos contínuos de gimbal (`[`/`]`) e zoom (`-`/`=`) liam `Input.is_physical_key_pressed(...)` independentemente do foco da janela.
- Não havia gestão explícita de monitores, modo de janela, limite de FPS, qualidade gráfica nem persistência dessas preferências.

Por outro lado, a base do simulador já era favorável: [rc_input.gd](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR/flight_lab/rc_input.gd) faz polling HTTP independente da janela a cada `50 ms` (`TIMEOUT_MS = 350`), e [project.godot](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR/flight_lab/project.godot) mantém o loop físico ativo em segundo plano (`low_processor_mode` desabilitado).

---

## 2. Arquitetura implementada

### 2.1 Separação de estados ([operation_env.gd](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR/flight_lab/operation_env.gd))
- **`evaluate_control_state(...)` separa explicitamente:**
  - `rc_link_lost`: `source == "RC2" and not rc.fresh()` (distinguindo `BRIDGE_OFFLINE`, `RC2_DISCONNECTED` e `RC2_STALE`).
  - `keyboard_focus_lost`: `source == "TECLADO" and not window_focused`.
  - `allow_rc2_control`: verdadeiro com `RC2` fresco mesmo **sem foco da janela** (suspenso apenas em modais do Jogo via `modal_open`).
  - `allow_keyboard_flight` / `allow_keyboard_shortcuts` / `allow_keyboard_camera`: só habilitados quando `_is_window_focused()` é verdadeiro e sem modais/edição de texto abertos.
  - `parallel_active`: `source == "RC2" and rc.fresh() and not window_focused` — indicado na barra superior do [pro_hud.gd](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR/flight_lab/pro_hud.gd) como **`RC 2 • PARALELO`**.
- **Sem armamento involuntário:** ao recuperar o link do RC 2 após um failsafe, o simulador exibe toast informativo (`RC 2 RECONECTADO — STICK ↑ OU CSC P/ ARMAR`), mantendo `armed = false` e exigindo sticks neutros antes de qualquer novo armamento.
- **Operação 100% sem mouse e sem Espaço no RC 2 (mesmo sem foco da janela):**
  - **Decolagem / Armamento direto no controle:** em solo (após sticks neutros), segurar **Stick Esquerdo ↑ por `0,45 s`** arma os motores e inicia a decolagem; segurar **Stick Esquerdo ↓ por `1,1 s`** em solo desarma; o **CSC** (`hold_s = 0,65 s`, `threshold = 0,58`) foi recalibrado para os cantos diagonais do gimbal circular do DJI RC 2 (`~0,68–0,71`).
  - `dial_trigger_mode` agora inicia em **`flick`** (`< 0,45 s`), dando acesso direto em voo a **Home/RTH (`Dial L ←`)**, **Flight Pause (`Dial L →`)**, **REC (`Dial R ←`)** e **Foto (`Dial R →`)**, preservando gimbal/zoom contínuos ao segurar.
  - Segurar os **2 Dials nos extremos por `0,45 s`** abre/fecha o **Menu Rápido RC 2** ([rc2_quick_menu.gd](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR/flight_lab/rc2_quick_menu.gd)) com 16 ações (incluindo `ARMAR / DESARM.`, RTH, Set Home, Pause, Foto, REC, Gimbal 0/-90, Modo C/N/S, Câmera, Mundo, Modo Game, Vento, GNSS/ATTI, APAS, Som e Reiniciar), entrando em hover automático em voo.
  - Confirmação nos menus (**Menu Rápido** e **Lobby / Resultados / Hall** em [game_ui.gd](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR/flight_lab/game_ui.gd)) aceita **Foto / Shutter (`shutter_seq`, se mapeado via `--probe`)** ou **`Dial R →`**, com navegação pelo Stick Direito e Dials.

### 2.2 Menus modais vs. operação paralela ([main.gd](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR/flight_lab/main.gd))
- Aberturas de menus modais do Modo Game (`Lobby`, `Hall`, `Resultados`) continuam suspendendo a simulação (`not modal_open`) e consomem contadores de sequência do RC 2 (`_seen_seqs`) para evitar disparo atrasado ao fechar o menu.
- O painel **Ambiente de operação (`F8`)** bloqueia apenas comandos de voo por **teclado**, permitindo que o piloto no DJI RC 2 continue voando normalmente enquanto um segundo operador altera FPS, qualidade ou saída de áudio.

### 2.3 Gestão de monitores, apresentação e desempenho ([operation_env.gd](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR/flight_lab/operation_env.gd), [env_ui.gd](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR/flight_lab/env_ui.gd))
- Persistência em `user://operation_env.json` (`op_mode`, `screen_index`, `window_mode`, `max_fps`, `quality`, `audio_out`).
- **Limitações conhecidas no GNOME / Wayland:**
  - Em **Tela cheia** (`--fullscreen --screen N`), `DisplayServer.window_set_current_screen` antes de entrar em fullscreen seleciona o monitor de destino no compositor.
  - Em **Janela convencional** (`--windowed`), o protocolo Wayland não permite posicionamento absoluto programático entre monitores; mova a janela manualmente ou via **`Super + Shift + ←/→`** no GNOME.
  - Se o monitor selecionado for desconectado, o Flight Lab recupera automaticamente para o **Monitor 1** (`resolve_valid_screen`).
- Controle de recursos (`RNF-01`): limite configurável via `Engine.max_fps` (`30`, `60`, `90`, `120` ou `Ilimitado`), qualidade (`Baixa`, `Média`, `Alta` ajustando sombras, `scaling_3d_scale` e `msaa_3d`) e leitura contínua de `FPS` e tempo de quadro (`ms`) em `F1` e `F8`.

### 2.4 Interface "Ambiente de operação" e Launcher ([tools/sis-simulator](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR/tools/sis-simulator))
- Atalho **`F8`** ou pílula **`AMBIENTE (F8)`** em [touch_controls.gd](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR/flight_lab/touch_controls.gd).
- Novas flags no launcher (preservando `--monitor` como sinônimo de `--no-flight`):
  - `--parallel`, `--station`, `--conventional`
  - `--screen N` (1-based)
  - `--fullscreen`, `--windowed`, `--maximized`
  - `--max-fps N` (`0` a `240`), `--quality baixa|media|alta`
  - Exemplo: `sis-simulator --parallel --screen 2 --fullscreen --max-fps 60`

---

## 3. Matriz de validação (`T01`–`T24`)

| ID | Cenário | Status automático | Status físico (Desktop ref.) | Observações |
|---|---|---|---|---|
| T01 | Decolar com RC 2 | Coberto (simulado) | Pendente validação física | Smoke valida eixo/armamento RC 2 |
| T02 | Clicar no 2º monitor | Coberto (`_focus_override = 0`) | Pendente validação física | `armed` e física mantidos |
| T03 | Digitar no terminal | Coberto (`_unhandled_key_input`) | Pendente validação física | Atalhos ignorados sem foco |
| T04–T05 | Pilotar sem foco (5 / 30 min) | — | Pendente validação física | Requer sessão real prolongada |
| T06 | CSC sem foco em solo | Coberto (`_handle_csc_toggle`) | Pendente validação física | Poll bridge independente de foco |
| T07 | Gimbal e zoom sem foco | Coberto (`allow_rc2_control`) | Pendente validação física | Dials RC 2 ativos; `[`/`]`/`-`/`=` isolados |
| T08 | Foto durante uso paralelo | Coberto (lógica + isolation) | Pendente validação física | Validar I/O disco com RC 2 ativo |
| T09 | Vídeo REC durante uso paralelo | Coberto (`recording` mantido) | Pendente validação física | `record_elapsed` segue contando |
| T10 | RTH sem foco | Coberto (`rth_active` mantido) | Pendente validação física | Cancelamento de foco restrito a Teclado |
| T11–T12 | Desconectar RC 2 / parar bridge | Coberto (`rc.valid = false`) | Pendente validação física | Failsafe acionado imediatamente |
| T13 | Reconectar RC 2 | Coberto (`not armed`) | Pendente validação física | Sem armamento automático |
| T14 | Perder foco em modo Teclado | Coberto (`_focus_override = 0`) | Pendente validação física | Desarma + cancela RTH |
| T15 | Usar Academy durante voo | Coberto (`academy` + telemetry) | Pendente validação física | Navegação sem interromper voo |
| T16–T18 | Trocar monitor / desconexão / fullscreen | Coberto (`resolve_valid_screen` + CLI) | Pendente validação física | Validar compositor GNOME/Wayland 2 telas |
| T19 | Reiniciar aplicação (preferências) | Coberto (`user://smoke_op_env.json`) | Pendente validação física | Salva e recarrega 6 preferências |
| T20 | Regressão geral | **Validado** | — | Smoke Godot + suites `academy` e `gui` |
| T21 | Aplicações simultâneas + métricas | — | Pendente validação física | Medir CPU/GPU/FPS em 2 monitores |
| T22 | Alternar foco repetidamente | Coberto por transição de estado | Pendente validação física | Validar alt-tab rápido no GNOME |
| T23 | Menus internos (`Lobby`/`Hall`/`F8`) | Coberto (`modal_open` + `env_ui`) | Pendente validação física | `_seen_seqs` evita ações presas |
| T24 | Curso, Jogo e Demonstração | **Validado** (automático) | Pendente validação física | Coberto por `academy` + smoke |

---

## 4. Instalação, execução e reversão

1. **Executar em operação paralela:**
   ```sh
   sis-simulator --parallel --screen 2 --fullscreen --max-fps 60
   ```
2. **Protocolo resumido de validação física (2 operadores):**
   - Abrir Terminal + Academy (`http://127.0.0.1:8796`) no Monitor 1; colocar Flight Lab no Monitor 2 (`--fullscreen --screen 2`) com o **DJI RC 2** ligado e em modo `RC2`.
   - Operador A arma via CSC, decola e navega pelos portais/alvos enquanto Operador B clica no navegador/terminal, digita texto (`k`, `r`, `Espaço`, `WASD`) e navega no Academy (`T01`–`T03`, `T06`–`T10`, `T15`).
   - Desconectar o cabo USB do RC 2 em voo pairado (`T11`), validar failsafe imediato, reconectar (`T13`) e confirmar que não há armamento automático.
   - Repetir com fonte `TECLADO` (`tecla 2`), tirar foco da janela (`T14`) e validar failsafe.
3. **Reversão:** remover `user://operation_env.json` (`~/.local/share/godot/app_userdata/SIS-SIMULATOR Flight Lab/operation_env.json`) se desejar restaurar preferências padrão ou reverter o commit da `FLIGHT-EXP01-A`.
