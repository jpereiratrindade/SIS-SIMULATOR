# FLIGHT-EXP00-B — Professional Visual Upgrade

Versão do pacote: 0.1.0-alpha.1. Base: FLIGHT-EXP00-A v0.1.0-alpha.1.

## Objetivo
Refinar a apresentação gráfica sem alterar a semântica dos comandos RC 2, a API HTTP, a dinâmica translacional e angular ou o mecanismo de failsafe do EXP00-A.

## Entregas
- HUD responsivo em coordenadas do viewport: modo, fonte, altitude local, velocidade, distância home, rumo local, status e diagnóstico dos sticks independentemente do armamento.
- Indicador de validade, pacote, idade local da última amostra (não latência USB) e FPS; F1 alterna diagnóstico.
- Céu procedural, iluminação, material de terreno, trilha, heliponto, cerca e árvores decorativas determinísticas.
- Quadricóptero procedural original, câmera frontal, LEDs e hélices animadas; não é modelo CAD DJI.
- Câmera externa com suavização de posição, FPV, VLOS e orbital; C alterna.
- Mantém o carregamento de GLB por --scene; esconde o ambiente sintético no cenário importado. Erro de GLB continua explícito e fatal, sem fallback silencioso.

## Execução e validação
Com a bridge desligada, Godot no PATH:

```bash
set -o pipefail
godot --headless --path flight_lab --rendering-method gl_compatibility -- --smoke-test
./tools/run_flight.sh
```

Marcadores esperados: `FLIGHT_SMOKE_READY`, `FLIGHT_EXP00_B_READY cameras=4 rotors=4`.
O smoke percorre quatro câmeras por alguns frames, não prova renderização visual nem pilotagem.
Verificar que não há erros de GDScript/shader e que as quatro câmeras são alternadas com C. F1 oculta/exibe diagnóstico. Testar teclado (2, Espaço), depois RC 2 (1, Espaço) com bridge ativa em terminal separado. Confirmar valores dos sticks com aeronave desarmada; verificar perda do link e rearme. Validar GLB real separado. Usar `FLIGHT_RENDERER=gl_compatibility ./tools/run_flight.sh` se Forward+ falhar.

## Limites
O terreno é plano fisicamente. Árvores, cerca, heliponto e malha importada são decorativos, sem colisões. Rumo local não é norte geográfico; altitude relativa à referência plana, não AGL sobre malha. A suavização de câmera é visual. Não há horizonte artificial calibrado, bateria, vento, mapa georreferenciado ou dinâmica proprietária DJI. Não houve teste Godot na preparação do pacote. Não alterar a lógica de voo antes de registrar a regressão operacional.
