# SIS-SIMULATOR

Simulador de voo 3D (**Flight Lab** em Godot 4), **Monitor Web** local para o controle **DJI RC 2** (`http://127.0.0.1:8795`) e **bridge** Python (`run.py`) que consome o repositório original `dji-rc2-linux-joystick` sem alterá-lo.

## Executar

### Comando único (`sis-simulator`) — recomendado

Instale o comando global (`~/.local/bin/sis-simulator`) e o atalho de aplicativo (`.desktop`) uma única vez (ou execute `./tools/sis-simulator` diretamente sem instalar):

```sh
./tools/sis-simulator --install
```

Depois disso, execute `sis-simulator` para levantar **tudo de uma vez** (ou combine as flags para desligar partes):

- **Tudo junto em um único comando (padrão):**
  ```sh
  sis-simulator
  ```
  Inicia (ou reutiliza) a **bridge DJI RC 2** (`http://127.0.0.1:8795`) e o portal **Academy** (`http://127.0.0.1:8796`, quando o pacote `academy/` é encontrado), abre os painéis web no navegador, abre o **Flight Lab 3D** direto no **Modo Game** (Lobby de Avatar + Hall de Pontuação) e encerra os serviços iniciados automaticamente ao fechar o simulador.
- **Tudo junto em Voo Livre (sem abrir direto no Modo Game):**
  ```sh
  sis-simulator --free
  ```
- **Sem abrir abas no navegador / sem Academy:**
  ```sh
  sis-simulator --no-web --no-academy
  ```
- **Apenas serviços web (Bridge + Monitor Web + Academy, sem abrir o Godot):**
  ```sh
  sis-simulator --no-flight
  ```
- **Apenas Simulador 3D (voo somente no teclado, sem bridge do RC 2):**
  ```sh
  sis-simulator --no-bridge
  ```

Opções úteis do `sis-simulator`:
- `-w`, `--web` / `--no-web`: abre (padrão) ou desativa a abertura automática dos painéis web no navegador
- `--game` / `--free` (`--no-game`): inicia o Flight Lab direto no Modo Game (padrão) ou em Voo Livre
- `--academy` / `--no-academy`: inicia/reutiliza (padrão) ou desativa o portal Academy (`:8796`)
- `--academy-port PORTA` / `--academy-root DIR` / `--academy-mode MODO`: configura porta, diretório do pacote `academy/` e modo inicial (`local`, `course`, `game`, `demo`)
- `--audio-out hdmi|default`: direciona o áudio do Flight Lab para a saída **HDMI** por padrão (`default` usa o dispositivo padrão do sistema)
- `--no-flight` (sinônimos `--bridge-only`, `--monitor`): inicia apenas os serviços web/bridge sem abrir o Godot
- `--no-bridge`: inicia apenas o simulador Godot (e o Academy, se ativo) sem bridge do RC 2
- `--parallel` / `--station` / `--conventional`: escolhe a modalidade operacional (`Paralela` permite usar o PC normalmente em outras janelas enquanto o RC 2 controla o drone)
- `--screen N` / `--fullscreen` / `--windowed` / `--maximized`: seleciona o monitor (`1`, `2`, ...) e o modo de apresentação da janela (em Wayland, `--fullscreen --screen N` envia ao monitor alvo; em janela use `Super+Shift+←/→`)
- `--max-fps N` / `--quality baixa|media|alta`: limita a taxa de quadros (ex.: `60`, `0` = ilimitado) e a qualidade gráfica
- `--world LEGACY|ARENA|PAMPA|FARM`: inicia direto em um dos 4 mundos disponíveis (funciona em Modo Game e em Voo Livre/Treinamento)
- `--scene CAMINHO.glb`: carrega um cenário GLB no Flight Lab
- `--renderer gl_compatibility`: altera o renderer do Godot (padrão `forward_plus`)
- `--toolbox NOME`: força execução da bridge no toolbox indicado (padrão `dji-rc2`)
- `--host HOST`: endereço de bind dos serviços HTTP locais (use `--host 0.0.0.0` para expor Academy/Co-Pilot e salas multiplayer na rede local)
- `-- --server=URL --room=COD --host-room --player=NOME`: repassa flags multiplayer diretamente ao Flight Lab (Godot)
- `--stick-mode MODO`: mapeamento dos sticks (`mode1`, `mode2` padrão, ou `mode3`)
- `--calibrate`: executa a calibração interativa do DJI RC 2
- `--probe`: executa a sonda passiva segura para mapear botões físicos (C/N/S, Pause/RTH, C1/C2, Foto/REC)
- `--debug`: exibe logs e valores brutos da bridge no terminal
- `--uninstall`: remove o comando global e o atalho `.desktop`

### Execução manual (bridge e GUI separados)

> **Importante:** `run.py` inicia **apenas a bridge e o servidor HTTP local no terminal** — ele **não** abre nenhuma janela gráfica automaticamente (nem o navegador nem o Godot).

Pré-requisitos:
- **Bridge:** Python 3.10+, dependências do motor (`pyusb`, `evdev`), regra udev do `dji-rc2-linux-joystick` instalada no host (`sudo ./install-udev.sh`) e, no Fedora Silverblue, o toolbox `dji-rc2`.
- **Flight Lab (GUI 3D):** Godot 4.3+ nativo no host (`godot` ou `godot4` no `PATH`, ou variável `GODOT_BIN`).

1. **Terminal 1 — iniciar a bridge e o servidor HTTP do monitor web** (no Fedora Silverblue com o toolbox `dji-rc2`):

   ```sh
   toolbox run -c dji-rc2 python3 run.py --debug
   ```

   Para ver a GUI do **Monitor Web**, abra `http://127.0.0.1:8795` no navegador.

2. **Terminal 2 (no host) — abrir a GUI 3D do Flight Lab em Godot:**

   ```sh
   ./tools/run_flight.sh
   ```

   Variantes úteis:
   ```sh
   GODOT_BIN=/caminho/para/godot ./tools/run_flight.sh
   FLIGHT_RENDERER=gl_compatibility ./tools/run_flight.sh
   ./tools/run_flight.sh --scene=/caminho/para/cenario.glb
   ```

Opções principais do `run.py`:
- `--port PORT` / `--host HOST`: endereço do monitor web (padrão `127.0.0.1:8795`)
- `--no-web`: executa apenas a bridge/joystick sem iniciar o servidor HTTP
- `--throttle-half`: mapeia a metade superior do throttle (repouso = zero; **não** use com o Flight Lab)
- `--rate HZ`: taxa de polling dos sticks (padrão `100`)
- `--calibrate`: executa a calibração interativa do motor original
- `--engine-root CAMINHO` ou variável `RC2_ENGINE_ROOT`: caminho do repositório
  `dji-rc2-linux-joystick` (padrão `../dji-rc2-linux-joystick`)
- `--stick-mode MODO`: define `mode1`, `mode2` ou `mode3` (ou usa a preferência salva em `~/.config/rc2-joystick/rc2_prefs.json`)
- `--debug`: imprime os valores brutos e de saída no terminal

## Funcionalidades DJI RC 2

O `SIS-SIMULATOR` integra todas as operações do controle DJI RC 2 entre a bridge, o Monitor Web (`http://127.0.0.1:8795`) e o Flight Lab (Godot 3D):

- **Sticks e Modos de Controle (`Modo 1`, `Modo 2`, `Modo 3`)**: troca ao vivo pelo Monitor Web ou via `--stick-mode`.
- **Armar, Decolar e Desarmar 100% pelo RC 2 (sem Espaço)**:
  - **Stick Esquerdo ↑ por `0,45 s`** em solo (após sticks centrados): arma os motores e inicia a decolagem automaticamente.
  - **CSC (Combination Stick Command)**: segurar ambos os sticks em diagonal para baixo-dentro ou baixo-fora por `0,65 s` (calibrado para o gimbal circular do RC 2, com limiar `0,58`) arma/desarma os motores em solo.
  - **Stick Esquerdo ↓ por `1,1 s`** em solo: desarma os motores (também disponível no tile `ARMAR / DESARM.` do Menu Rápido).
- **Dials físicos (dedicados a Gimbal e Zoom)**:
  - **Dial Esquerdo (`ABS_RY`)**: dedicado exclusivamente à inclinação do gimbal (`-90°` nadir até `+30°`, refletido na câmera FPV e no modelo 3D).
  - **Dial Direito (`ABS_RZ`)**: dedicado exclusivamente ao zoom da câmera (`1.0x` a `4.0x`).
  - **Atalhos nos Dials, Botão C2 e Menu Rápido OSD 100% sem mouse (`Flick` ativo por padrão)**: no DJI RC 2 (`RC331`), o pacote USB `06/01` entrega os 4 sticks e os 2 dials. Por padrão o modo **`Toque Rápido (Flick < 0,45s)`** já vem ativo nos Dials sem atrapalhar gimbal/zoom contínuos (`Dial L ←` Home/RTH · `Dial L →` Flight Pause · `Dial R ←` REC · `Dial R →` Foto). Além disso, **segurar os 2 Dials juntos nos extremos por `0,45 s`** abre o **Menu Rápido RC 2** (`F9` no teclado) com as **17** funções do simulador (incluindo **`SALA ONLINE`**) navegáveis direto pelo Stick Direito / Dials (entrando automaticamente em *hover/pause* em voo). Nos modais do Modo Game (**Lobby / Resultados / Hall**), **Foto / Shutter** ou **`Dial R →`** confirmam, **`CRIAR SALA` / `SALA <CÓDIGO>`** é acessível pelo Stick, e **2 Dials segurados** ou **`C2`** criam/anunciam a sala multiplayer diretamente (além da ação configurável `create_room` para `C1`, `C2` ou Dials no Monitor Web `:8795`).
- **Controles na tela do Flight Lab, Monitor Web (`:8795`) e Co-Pilot (`:8796`)**: botões clicáveis para **Foto**, **Filmagem (REC)**, **Modo Foto / Intervalo (`2s`/`5s`)**, **Home (RTH)**, **Set Home**, **Pause**, **Modo `C/N/S`**, **Mundo (`LEGACY` / `ARENA` / `PAMPA` / `FARM`)**, **Ambiente**, **Cenários**, **GNSS/ATTI** e **APAS**, além de **sliders contínuos + entrada numérica manual** para **velocidade do vento (`0–25 m/s`)** e **bateria (`0–100%`)** tanto no Monitor Web quanto no Co-Pilot.
- **Modo Game, Áudio e Vento Dinâmico**:
  - **Anéis de checkpoint estáticos**: orientados na direção de passagem em todos os circuitos do Modo Game.
  - **Áudio procedural integrado**: trilha sonora suave (*Retro-Flight Soft Arcade Lounge*) e efeitos sonoros polifônicos de motores, foto, checkpoint e alertas (`L` silencia áudio, `Shift+L` liga/desliga música e `F6` alterna saída HDMI/padrão).
  - **Direção aleatória dinâmica do vento**: sempre que o vento estiver ativo (perfis `BRISA`, `MODERADO`, `FORTE`, `ALEATÓRIO` ou velocidade customizada), a direção do vento varia continuamente ao longo do voo.
- **Seleção de Mundos (Treinamento e Modo Game)**:
  - **4 mundos integrados**: `LEGACY` (Campo experimental padrão), `ARENA` (Arena SISTER — circuito 3D), `PAMPA` (Bioma Pampa — monitoramento de rebanho bovino, açude e capões com repulsão ativa de copa) e `FARM` (Campo Experimental Agrícola — talhões, pivô, torre e linhas de inspeção).
  - Troque o mundo ao vivo pelo botão `MUNDO:` na tela de Voo Livre/Treinamento, pela tecla `F7`, pelo seletor de mundo do Lobby do Modo Game (`🎓 TREINAR NESTE MUNDO` ou `▶ INICIAR JOGO`), por `--world=<ID>` no `sis-simulator` ou pelo Portal Academy (`:8796`).
- **Operação paralela & Ambiente de operação (`F8`)**:
  - Com a fonte em `DJI RC 2` (`1`), perder o foco da janela não desarma os motores nem cancela o RTH, permitindo usar terminal, navegador e Academy em paralelo (especialmente em múltiplos monitores: `sis-simulator --parallel --screen 2 --fullscreen --max-fps 60`).
  - Atalhos e voo por teclado ficam automaticamente isolados enquanto a janela estiver sem foco (proteção de foco mantida quando a fonte ativa for `Teclado`).
  - Abra o painel **Ambiente de operação (`F8` ou botão `AMBIENTE (F8)`)** para configurar modalidade, monitor, janela, FPS, qualidade gráfica, dispositivo e áudio (salvos em `user://operation_env.json`; detalhes em [FLIGHT-EXP01-A.md](file:///run/media/jpereiratrindade/labeco10T/dev/python/SIS-SIMULATOR/docs/FLIGHT-EXP01-A.md)).
- **Chave C / N / S**, **Flight Pause**, **Home (RTH com altitude configurável + Set Home Point)**, **Foco (AF)**, **Foto/Shutter (PNG + JSON em `~/Pictures/SIS-SIMULATOR/`)**, **Gravação (REC + JSON de clipe)** e **botões personalizáveis C1 / C2**: disponíveis no painel web, na tela do simulador e por atalhos de teclado no Flight Lab:
  - `1` / `2`: alternar `RC 2` / `Teclado` (em solo) · `Espaço` ou `CSC`: armar/desarmar
  - `M`: modo `CINE / NORMAL / SPORT` · `P`: Flight Pause · `H`: ativar/cancelar Home (RTH) · `U`: Set Home Point
  - `C`: câmera (`EXTERNA / FPV / VLOS / ORBITAL`) · `G`: gimbal `0° / -90°` · `[` / `]`: inclinar gimbal · `-` / `=`: zoom
  - `F`: travar foco AF · `K`: tirar foto · `V`: iniciar/parar filmagem · `I`: alternar intervalo de foto (`Única / 2s / 5s`)
  - `N`: próximo cenário de desafio · `F7`: alternar mundo (`LEGACY / ARENA / PAMPA / FARM`) · `B`: vento (`0 / 4 / 8 / 12 m/s`) · `T`: alternar GNSS/ATTI · `O`: alternar APAS · `X`: simular perda de sinal O4
  - `F2` / `F3`: acionar `C1` / `C2` · `F4`: Modo Game / Escolher Avatar · `F5`: Hall de Pontuação · `F6`: alternar saída de áudio (`HDMI` / sistema) · `F8`: Ambiente de operação · `F9`: Menu Rápido RC 2 · `F10`: criar/anunciar sala multiplayer · `L`: som mudo · `Shift+L`: música do Modo Game ON/OFF · `F1`: diagnóstico HUD · `R`: reiniciar

## Multiplayer Online (N Players) e Co-Pilot

O simulador suporta **N pilotos simultâneos** conectados ao mesmo servidor **Academy / Co-Pilot (`:8796`)** via desktop (Flight Lab) e interface web:

- **Salas com código compartilhável (6 caracteres):**
  - Crie uma sala pelo **Lobby / Resultados** do Flight Lab, pelo controle DJI RC 2 (**`2 Dials`** / **`C2`** nos modais ou **`SALA ONLINE`** no Menu Rápido), pela tecla **`F10`**, pelas flags `--host-room` / `--room=<CÓDIGO>` ou pela página **Co-Pilot** (`http://<HOST>:8796/copilot?room=<CÓDIGO>`).
  - Ao criar a sala no jogo, o código é exibido na tela e copiado automaticamente para a área de transferência.
- **Drones 3D remotos e trilhas separadas:** cada piloto recebe cor própria, aparece como drone 3D com rótulo de callsign no espaço aéreo e tem seu **trajeto colorido individual** desenhado no minimapa do Flight Lab e no mapa 2D do Co-Pilot.
- **Controle por jogador no Co-Pilot:** na página `/copilot`, selecione **`TODOS`** ou um **jogador específico** na barra de pilotos da sala para ajustar individualmente **velocidade contínua do vento**, **bateria (%)**, GNSS/ATTI, APAS, pausa, retorno, mensagem no HUD, reset ou limpeza de rastro.
- **Exemplo prático em rede local (LAN):**
  - **Máquina Host (Jogador 1 + servidor da sala):**
    ```sh
    sis-simulator --host 0.0.0.0
    ```
  - **Máquina Convidada (Jogador 2 conectando pelo código `ABC123`):**
    ```sh
    sis-simulator --no-academy -- --server=http://<IP-DO-HOST>:8796 --room=ABC123 --player=Piloto2
    ```
- **Desafios operacionais do dia a dia**:
  - 6 cenários práticos: `Livre`, `Inspeção & Foto` (Torre 14 m e postes/cabos aéreos), `Vento Forte + RTH` (12 m/s + rajadas), `Falha GNSS (ATTI)` (sem freio automático + deriva), `Bateria Crítica` (Smart RTH regressivo e pouso automático <= 10%) e `VLOS Nose-In` (comandos espelhados + radar Home).
  - Obstáculos com colisão real, sensores de proximidade/freio **APAS** (desligados no modo `SPORT`) e alerta de obstáculo mais alto que a altitude de RTH.
- **Calibração fina ao vivo**: ajuste de *deadzone* e inversão por canal direto no Monitor Web (`/api/calibration`), com opção de salvar em `~/.config/rc2-joystick/calibration.json`.
- **Sonda passiva segura (`--probe`)**: como o pacote DUML `06/01` expõe apenas os 6 eixos analógicos, execute `sis-simulator --probe -- --sim --write-map` com o RC 2 plugado para inspecionar pacotes passivos e gerar `~/.config/rc2-joystick/button_map.json`.

## Integração com `dji-rc2-linux-joystick`

O código original (`duml.py`, `rc2link.py`, `rc2_joystick.py`) permanece intocado
fora deste projeto e é carregado em runtime pelo adaptador `gui/bridge.py`.

`gui/rc2_compat.py` isola a compatibilidade de descoberta USB para containers
`toolbox` rootless: quando `RC2()` não encontra o controle porque o contexto em
cache da `libusb` não recebe eventos `udevd` do host, o adaptador reinicializa o
backend `libusb1` antes de tentar novamente — evitando qualquer patch no código
original.

## Validar

Testes unitários e de integração do portal Academy:

```sh
python3 -m unittest discover -s academy -t . -v
```

Testes unitários e de integração da bridge/launcher:

```sh
toolbox run -c dji-rc2 python3 -m unittest discover -s gui -t . -v
```

Smoke test do Flight Lab (Godot):

```sh
./tools/sis-simulator --no-bridge --smoke-test
# alternativa headless:
godot --headless --path flight_lab --rendering-method gl_compatibility -- --smoke-test
```

## Licença e créditos

- Este projeto (`SIS-SIMULATOR`) é distribuído sob a licença [MIT](LICENSE)
  (`Copyright (c) 2026 José Pedro Trindade`).
- Consome externamente o projeto
  [rusty407/dji-rc2-linux-joystick](https://github.com/rusty407/dji-rc2-linux-joystick)
  (`Copyright (c) 2026 Rusty407`, licença MIT), sem modificar nem embutir seu
  código-fonte neste repositório. Veja os detalhes em [ORIGIN.md](ORIGIN.md).
