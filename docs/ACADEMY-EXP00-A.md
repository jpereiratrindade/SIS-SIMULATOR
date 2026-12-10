# ACADEMY-EXP00-A — Constituição experimental

Versão do módulo: 0.1.0-alpha.1. Referência consultada: SIS-SIMULATOR main `ed6dac6db3ac356588142688372f254f3b503b0c`.

## Objetivo

Constituir um portal pedagógico local independente no mesmo repositório. Não alterar `gui/`, `flight_lab/`, `run.py`, `VERSION` ou o launcher. Não integrar SIS-IDENTITY nesta etapa.

## Execução

Na raiz do projeto, com Python 3.10+:

```sh
python3 -m unittest academy.test_academy -v
python3 -m academy
```

Portal: http://127.0.0.1:8796. Monitor existente: http://127.0.0.1:8795 (iniciar separadamente). O portal só abre o monitor: não seleciona cenário, não envia comandos e não inicia o Flight Lab. Use `--port` para mudar a porta do Academy; `--db /caminho/arquivo.sqlite3` para isolar dados. Banco padrão em `$XDG_DATA_HOME/sis-simulator/academy/academy.sqlite3` (ou `~/.local/share/...`). Não há dependências externas.

## Protocolo

1. Na administração, criar curso fictício, perfil fictício, módulo vinculado a um dos seis identificadores de cenário existentes e matrícula.
2. Na área do aluno, escolher o perfil e consultar módulos matriculados.
3. Abrir o monitor e escolher o cenário manualmente. Marcar realização apenas como autodeclaração.
4. Reiniciar o portal e conferir persistência. Executar o simulador normalmente e verificar ausência de regressão em bancada.

## Limites e segurança

Somente loopback, com checagem de Host, origem quando enviada e token de proteção contra CSRF. Não existe autenticação, autorização por papéis ou separação de usuários. Não inserir dados pessoais reais, não publicar via proxy, túnel ou rede. Não há avaliação automática, telemetria integrada, evidências verificadas, turmas, emissão de certificados ou ligação a identidades reais. O SQLite é apenas o registro local experimental; não é trilha de auditoria. O token CSRF não é autenticação. A simulação não certifica competência operacional real.

## Próximos experimentos

- EXP00-B: após estabilização do trabalho em andamento no simulador, entrada de navegação comum e contrato de sessão de missão, sem alterar controles de hardware.
- EXP01-A: turmas, conteúdos e matrículas ampliadas.
- EXP02-A: importação de relatório de voo versionado; distinguir telemetria, autodeclaração e avaliação do instrutor.
- Integração opcional futura: SIS-IDENTITY, autenticação Passkey/QR Code e autorização. Nenhuma dependência nesta baseline.
