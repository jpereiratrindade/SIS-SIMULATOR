# ACADEMY-EXP00-D — Modos Demonstração, Curso, Game (3D Checkpoints) e Local

Versão do módulo: `0.1.0-alpha.1` (evolução sobre `ACADEMY-EXP00-C`).

## Os 4 modos de operação

1. **Demonstração (`demo`):**
   - Popula automaticamente dados fictícios quando o banco está vazio e abre o cenário `INSPECAO_FOTO` com `Piloto Demo 01` no Flight Lab (`ACADEMY: DEMONSTRAÇÃO`, destaque âmbar).
2. **Curso (`course`):**
   - Vincula o currículo local ao Flight Lab (`ACADEMY: CURSO`, destaque ciano), aplicando o primeiro módulo/curso cadastrado ou o módulo específico acionado pela **Área do Aluno** (`Iniciar no Flight Lab`), com resumo pós-pouso anotado para a trilha curricular.
3. **Game (`game`):**
   - Página dedicada **Arena Game 3D** (`/game`) com 3 circuitos (`Circuito Slalom & Torre`, `Desafio Vento Forte`, `Sobrevivência ATTI`).
   - No Flight Lab (`flight_lab/game_mode.gd`, `flight_lab/pro_hud.gd`), renderiza **5 anéis luminosos 3D** sem colisões com obstáculos, alvo no Radar Home/VLOS, cronômetro de 120s, pontuação em tempo real (`+150` por checkpoint, `+50` por foto até 4, `+250` pouso de precisão, `+2/s` de bônus de tempo, `-150` por colisão) e medalhas (`OURO >= 1000`, `PRATA >= 700`, `BRONZE >= 400`).
4. **Local (`local`):**
   - Ambiente limpo e voo livre (`LIVRE`) para cadastros manuais e testes independentes.

## Validação

```sh
python3 -m unittest discover -s academy -t . -v
godot --headless --path flight_lab --rendering-method gl_compatibility -- --smoke-test
toolbox run -c dji-rc2 python3 -m unittest discover -s gui -t . -v
```
