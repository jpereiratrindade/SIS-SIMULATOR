# ACADEMY-EXP00-E — Co-Pilot (Telemetria ao vivo na porta 8796) e Áudio Procedural

Versão do módulo: `0.1.0-alpha.1` (evolução sobre `ACADEMY-EXP00-D`).

## Entregas

- **Canal de Telemetria Flight Lab → Academy (`academy/telemetry.py`, `flight_lab/academy_sync.gd`):**
  - O Flight Lab envia posição 3D `(x, z, altitude)`, velocidade, distância ao Home, rumo, bateria, GNSS/ATTI, sinal O4, vento, gimbal/zoom, fotos/clips, colisões e placar do Game para `POST /api/telemetry` a ~5 Hz.
  - Buffer circular thread-safe (`TelemetryHub`) armazena os últimos 360 pontos de trajetória em memória (zerando automaticamente ao trocar de cenário ou via botão `Limpar rastro`).
- **Console e Mapa Tático `/copilot` (`academy/views.py`, `academy/assets.py`):**
  - Mapa 2D em tempo real (canvas com grade métrica de 10 m, Torre 14m, Postes/Cabos 8,5m, Cerca Oeste, Home Pad, anéis 3D do Game e seta de proa do drone).
  - Telemetria instantânea, painel de alertas, log de eventos e **Console de Intervenção do Co-Pilot**: envio de avisos de rádio ao HUD do piloto e comandos remotos (vento, GNSS/ATTI, perda O4 6s, ajuste de bateria, RTH, Pause e Reset).
  - Suporte opcional à rede local via `python3 -m academy --host 0.0.0.0` para abrir `/copilot` de outro dispositivo na LAN.
- **Áudio procedural em toda a experiência (`flight_lab/sound_fx.gd`, `academy/assets.py`):**
  - Flight Lab sintetiza em PCM 16-bit (sem arquivos externos): loop dinâmico dos rotores modulado por velocidade/vento/modo, chime de armar/desarmar, obturador de foto, pips de gravação REC, colisão, checkpoints/medalhas do Game, bip de RTH/bateria crítica e rádio do Co-Pilot (atalho `L` ou botão `SOM: ON/OFF`).
  - Portal Co-Pilot inclui avisos sonoros via Web Audio API (`Som Co-Pilot: ON/OFF`) para comandos de rádio, fotos, checkpoints e alertas críticos.

## Validação

```sh
python3 -m unittest discover -s academy -t . -v
godot --headless --path flight_lab --rendering-method gl_compatibility -- --smoke-test
toolbox run -c dji-rc2 python3 -m unittest discover -s gui -t . -v
```
