# Origem

Aplicação independente desenvolvida para consumir o projeto original
`dji-rc2-linux-joystick` sem modificar seu código-fonte.

- Motor consumido: `git@github.com:rusty407/dji-rc2-linux-joystick.git`
- Commit de referência validado: `20e1f522847a21174b847a517d8bbfb0e1fe3583` (`2026-10-09`, `Rewrite README, tidy up comments`)
- Licença do motor original: MIT License — Copyright (c) 2026 Rusty407

Somente a interface web, o adaptador da bridge e a camada de compatibilidade
(`gui/rc2_compat.py`) fazem parte deste repositório. O código-fonte do motor
permanece fora deste diretório, sendo carregado externamente via `--engine-root`,
`RC2_ENGINE_ROOT` ou pelo caminho padrão `../dji-rc2-linux-joystick`.
Repositório: https://github.com/jpereiratrindade/SIS-SIMULATOR
