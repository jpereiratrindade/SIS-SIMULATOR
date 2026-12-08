# SIS-SIMULATOR

Interface web e adaptador Python independente para monitorar e operar o controle
**DJI RC 2** no Linux consumindo o repositório original
`dji-rc2-linux-joystick` sem alterá-lo.

## Executar

Requer Python 3.10+, as dependências do motor (`pyusb`, `evdev`) e a regra udev
do `dji-rc2-linux-joystick` instalada no host (`sudo ./install-udev.sh`).

No Fedora Silverblue com o toolbox `dji-rc2`:

```sh
toolbox run -c dji-rc2 python3 run.py --debug
```

Acesso local: `http://127.0.0.1:8795`.

Opções principais:
- `--port PORT` / `--host HOST`: endereço do monitor web (padrão `127.0.0.1:8795`)
- `--no-web`: executa apenas a bridge/joystick sem iniciar o servidor HTTP
- `--throttle-half`: mapeia a metade superior do throttle (repouso = zero)
- `--rate HZ`: taxa de polling dos sticks (padrão `100`)
- `--calibrate`: executa a calibração interativa do motor original
- `--engine-root CAMINHO` ou variável `RC2_ENGINE_ROOT`: caminho do repositório
  `dji-rc2-linux-joystick` (padrão `../dji-rc2-linux-joystick`)

## Integração com `dji-rc2-linux-joystick`

O código original (`duml.py`, `rc2link.py`, `rc2_joystick.py`) permanece intocado
fora deste projeto e é carregado em runtime pelo adaptador `gui/bridge.py`.

`gui/rc2_compat.py` isola a compatibilidade de descoberta USB para containers
`toolbox` rootless: quando `RC2()` não encontra o controle porque o contexto em
cache da `libusb` não recebe eventos `udevd` do host, o adaptador reinicializa o
backend `libusb1` antes de tentar novamente — evitando qualquer patch no código
original.

## Validar

```sh
toolbox run -c dji-rc2 python3 -m unittest discover -s gui -t . -v
```

## Licença e créditos

- Este projeto (`SIS-SIMULATOR`) é distribuído sob a licença [MIT](LICENSE)
  (`Copyright (c) 2026 José Pedro Trindade`).
- Consome externamente o projeto
  [rusty407/dji-rc2-linux-joystick](https://github.com/rusty407/dji-rc2-linux-joystick)
  (`Copyright (c) 2026 Rusty407`, licença MIT), sem modificar nem embutir seu
  código-fonte neste repositório. Veja os detalhes em [ORIGIN.md](ORIGIN.md).
