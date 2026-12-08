# SIS-SIMULATOR FLIGHT-EXP00-A — 0.1.0-alpha.1

Base revisada: SIS-SIMULATOR main 651c706; PARALAXE main 6610198.
Patch aditivo, MIT, sem alterar bridge, monitor ou upstream. Godot e Blender são dependências externas, não redistribuídas. Modelos de levantamentos permanecem fora do Git.

## Ambiente Fedora Silverblue

Godot 4.3+ nativo no host (editor oficial Linux, extraído em diretório do usuário), executável via GODOT_BIN. Blender 4.x opcional para conversão. Não usar Flatpak sem conferir permissões de arquivos/rede. Não há download automático. A bridge continua no toolbox dji-rc2 existente. O renderer padrão do launcher é Forward+ (Vulkan); fallback FLIGHT_RENDERER=gl_compatibility.

Terminal 1 (drone físico DESLIGADO; RC 2 ligado, USB):

```sh
toolbox run -c dji-rc2 python3 run.py --debug
```

Não usar --throttle-half. Terminal 2 no host, raiz do SIS-SIMULATOR:

```sh
GODOT_BIN=/caminho/para/godot ./tools/run_flight.sh
```

Modo 2 presumido. Confira direção dos eixos no monitor e no HUD em voo virtual antes de treinar. 1 = RC2; 2 = teclado (somente em solo, desarmado após troca); Espaço = armar com sticks neutros / desarmar (hold em voo); C = câmera; M = modo; R = reiniciar; Esc = sair. Teclado WASD, setas cima/baixo, Q/E. Perda de link, amostra antiga >350 ms ou perda de foco: desarma e freia progressivamente, mantendo posição aproximada; exige rearme explícito. Não envia comandos ao drone real. O monitor não precisa estar aberto no navegador.

## PARALAXE: importar malha

Use OBJ original e seus MTL/texturas adjacentes. O usuário deve confirmar unidade de escala e eixo vertical antes da conversão; não se presume que todo OBJ ODM está em metros nem que seja Z-up. Use somente arquivos locais confiáveis. Exemplo (se confirmado Z-up e unidade em metros):

```sh
blender --background --factory-startup --python-exit-code 1 \
  --python tools/paralaxe_to_glb.py -- \
  --dataset /dados/levantamento01 \
  --output /dados/cenarios/levantamento01.glb \
  --up Z --meters-per-unit 1
./tools/run_flight.sh --scene=/dados/cenarios/levantamento01.glb
```

Conversor gera GLB e manifesto JSON ao lado, sem alterar fonte; centraliza XY e usa menor Z como piso local em Blender, exporta Y-up. Não preserva CRS/georreferenciamento nem valida textura, escala ou colisão. Hash refere-se só ao OBJ. Cenário GLB é visual; piso matemático horizontal permanece, altitude local não é AGL real, posição inicial pode estar dentro/abaixo da malha. Não usar cenário real para avaliar segurança, distância de obstáculos ou precisão. DSM/DTM, colisões, ponto de decolagem georreferenciado e missões ficam para etapa seguinte. Modelos grandes podem exigir simplificação externa. Não há integração de rede com Paralaxe: somente contrato de arquivos.

## Validação

```sh
toolbox run -c dji-rc2 python3 -m unittest discover -s gui -t . -v
GODOT_BIN=/caminho/para/godot "$PWD/tools/run_flight.sh" --smoke-test
# alternativa headless:
godot --headless --path flight_lab --rendering-method gl_compatibility -- --smoke-test
```

Verificar FLIGHT_SMOKE_READY e ausência de erros. Exercício manual: teclado, armar, decolar, parar, girar, trocar câmeras, pousar; repetir com RC2; desligar RC2 em voo virtual, verificar desarme e hold; religar e confirmar que não rearma sozinho. Testar GLB simples e malha real, conferir escala/orientação/textura. O modelo é cinemático com aceleração limitada, não física de rotores ou firmware DJI. Sem vento, bateria, RTH ou colisões; não substitui treinamento real supervisionado. Poll HTTP 20 Hz, physics 60 Hz padrão; não promete latência do rádio. C++26 reservado a etapa posterior. Não executar bridge em rede externa.
