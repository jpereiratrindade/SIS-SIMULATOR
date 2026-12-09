# ACADEMY-EXP00-B — Interface e estrutura pedagógica

Versão do módulo: `0.1.0-alpha.1` (evolução sobre `ACADEMY-EXP00-A`).

## Objetivo

Construir a interface pedagógica e a estrutura curricular do **SIS-SIMULATOR Academy** com identidade visual alinhada ao ecossistema **SISTER**, mantendo independência total dos processos (`Flight Lab`, `Monitor RC 2` e `Academy`), zero dependências externas e nenhum vínculo com `SIS-IDENTITY` nesta etapa.

## Entregas

- **Navegação lateral SISTER (`academy/assets.py`, `academy/views.py`):**
  - Seção `AMBIENTE`: `Visão geral` (`/`), `Cursos` (`/courses`), `Turmas` (`/cohorts`), `Alunos` (`/student`), `Missões` (`/missions`), `Avaliações` (`/assessments`), `Relatórios` (`/reports`) e `Administração` (`/admin`).
  - Seção `LABORATÓRIOS`: atalho para `Flight Lab` e link externo para `Monitor RC 2` (`http://127.0.0.1:8795/`).
- **Dashboard (`/`):** hero banner com ilustração vetorial própria (sem imagens externas), indicadores agregados, cursos em destaque, laboratório de missões, atividade recente e botão de 1 clique para carregar dados fictícios de demonstração.
- **Cursos, turmas e matrículas (`academy/store.py`):**
  - Migração automática e não destrutiva de bancos SQLite criados no `ACADEMY-EXP00-A`.
  - Suporte a nível, carga horária, descrição de cursos, turmas (período, instrutor fictício, situação) e matrículas vinculadas a turmas.
- **Catálogo visual de missões (`academy/missions.py`):** os 6 cenários reais do Flight Lab (`LIVRE`, `INSPECAO_FOTO`, `VENTO_RTH`, `FALHA_GNSS`, `BATERIA_CRITICA`, `VLOS_NOSE_IN`) com condições operacionais, objetivos pedagógicos e atalhos de controle.
- **Avaliações manuais e relatórios (`/assessments`, `/reports`, `/reports.csv`):** separação explícita entre autodeclaração do aluno e observação manual do instrutor, mais exportação CSV com neutralização de fórmulas.
- **Modo de operação (`demo` / `local`):**
  - Seletor persistente na barra lateral (`Demonstração` vs `Local`), painel de controle em `/admin` (ativar modo, restaurar dados de demonstração ou zerar banco local) e flag de inicialização `python3 -m academy --mode demo`.
  - No modo `demo`, ao ser ativado com o banco vazio, os cursos, turmas, módulos, perfis e observações fictícias são populados automaticamente.

## Segurança e limites

- Somente loopback (`127.0.0.1`), validação estrita de `Host`, `Origin` (compatível com Firefox `Origin: null` apenas quando `Sec-Fetch-Site: same-origin`), `Content-Type`, limite de payload, proteção CSRF e `Content-Security-Policy` restritiva, com `Referrer-Policy: same-origin`.
- Sem autenticação/autorização (`SIS-IDENTITY` reservado para etapa futura). Não usar dados pessoais reais.
- Sem telemetria automática do Flight Lab nem emissão de certificados operacionais.

## Validação

```sh
python3 -m unittest discover -s academy -t . -v
python3 -m academy --mode demo
```
