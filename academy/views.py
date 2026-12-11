"""HTML views and CSV export for SIS-SIMULATOR Academy (ACADEMY-EXP00-B)."""
import csv
import html
import io

from . import assets, missions, store, worlds


def esc(value):
    return html.escape(str(value), quote=True)


def options(rows, key, empty_label=None):
    parts = []
    if empty_label is not None:
        parts.append(f'<option value="">{esc(empty_label)}</option>')
    for r in rows:
        parts.append(f'<option value="{r["id"]}">{esc(r[key])}</option>')
    return "".join(parts)


def hidden(name, value):
    return f'<input type="hidden" name="{esc(name)}" value="{esc(value)}">'


def form_box(token, action, fields, button, disabled=False, next_path=None, btn_class="btn primary"):
    extra = hidden("next", next_path) if next_path else ""
    dis = " disabled" if disabled else ""
    return (
        f'<form method="post" action="/action">'
        f'{hidden("csrf", token)}{hidden("action", action)}{extra}{fields}'
        f'<button type="submit" class="{esc(btn_class)}"{dis}>{esc(button)}</button>'
        f"</form>"
    )


def select_field(name, title, opts, required=True):
    req = " required" if required else ""
    return f"<label>{esc(title)}<select name=\"{esc(name)}\"{req}>{opts}</select></label>"


def text_field(name, title, max_len=120, required=True, placeholder=""):
    req = " required" if required else ""
    ph = f' placeholder="{esc(placeholder)}"' if placeholder else ""
    return f'<label>{esc(title)}<input name="{esc(name)}" maxlength="{int(max_len)}"{req}{ph}></label>'


def number_field(name, title, value, min_v, max_v):
    return (
        f'<label>{esc(title)}'
        f'<input type="number" name="{esc(name)}" value="{int(value)}" min="{int(min_v)}" max="{int(max_v)}" required>'
        f"</label>"
    )


def progress_bar(pct):
    clamped = max(0, min(100, int(pct)))
    return (
        '<div class="progress-track">'
        f'<div class="progress-fill" style="width:{clamped}%"></div>'
        "</div>"
    )


_MODES_UI = (
    ("demo", "Demonstração", "warn", "demo-active"),
    ("course", "Curso", "accent", "course-active"),
    ("game", "Game", "ok", "game-active"),
    ("local", "Local", "", "local-active"),
)


def _mode_meta(op_mode):
    for key, label, pill_cls, active_cls in _MODES_UI:
        if key == op_mode:
            return label, pill_cls, active_cls
    return "Local", "", "local-active"


def render_layout(
    active,
    page_title,
    subtitle,
    body,
    monitor_url,
    status_msg=None,
    top_actions="",
    token="",
    operation_mode="local",
    active_scenario="LIVRE",
    active_world="LEGACY",
    current_path="/",
):
    env_links = [
        ("dashboard", "/", "Visão geral", "dashboard"),
        ("courses", "/courses", "Cursos", "courses"),
        ("cohorts", "/cohorts", "Turmas", "cohorts"),
        ("student", "/student", "Alunos", "students"),
        ("worlds", "/worlds", "Mundos", "missions"),
        ("missions", "/missions", "Missões", "missions"),
        ("game", "/game", "Game", "game"),
        ("assessments", "/assessments", "Avaliações", "assessments"),
        ("reports", "/reports", "Relatórios", "reports"),
        ("admin", "/admin", "Administração", "admin"),
    ]
    nav_env = "".join(
        f'<a class="nav-link{" active" if key == active else ""}" href="{href}">'
        f'{assets.icon(ic)}<span>{esc(label)}</span></a>'
        for key, href, label, ic in env_links
    )
    nav_labs = (
        f'<a class="nav-link{" active" if active == "copilot" else ""}" href="/copilot">'
        f'{assets.icon("radar")}<span>Co-Pilot (Telemetria)</span></a>'
        f'<a class="nav-link{" active" if active == "flight_lab" else ""}" href="/missions#flight-lab">'
        f'{assets.icon("lab")}<span>Flight Lab</span></a>'
        f'<a class="nav-link" href="{esc(monitor_url)}" target="_blank" rel="noopener noreferrer">'
        f'{assets.icon("missions")}<span>Monitor RC 2 ↗</span></a>'
    )
    flash = f'<div class="flash-ok">{esc(status_msg)}</div>' if status_msg else ""
    mode_label, mode_pill_cls, _ = _mode_meta(operation_mode)
    mode_box = ""
    if token:
        mode_forms = "".join(
            form_box(
                token,
                "set_mode",
                hidden("mode", m_key),
                m_label,
                next_path=current_path,
                btn_class=f"mode-btn {m_act}" if operation_mode == m_key else "mode-btn",
            )
            for m_key, m_label, _, m_act in _MODES_UI
        )
        mode_box = (
            '<div class="mode-box">'
            '<div class="mode-head">'
            "<span>Modo de operação</span>"
            f'<span class="pill {esc(mode_pill_cls)}">{esc(mode_label)}</span>'
            "</div>"
            f'<div class="mode-toggle">{mode_forms}</div>'
            f'<p class="mode-help">Mundo: <code>{esc(active_world)}</code> · Cenário: <code>{esc(active_scenario)}</code>. Demonstração, Curso, Game e Local sincronizam ao vivo.</p>'
            "</div>"
        )

    return (
        "<!doctype html><html lang=\"pt-BR\"><head>"
        "<meta charset=\"utf-8\">"
        "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">"
        f"<title>{esc(page_title)} · SIS-SIMULATOR Academy</title>"
        '<link rel="stylesheet" href="/academy.css">'
        "</head><body>"
        '<div class="app-shell">'
        '<aside class="sidebar">'
        '<div class="brand-lockup">'
        f'<div class="brand-mark">{assets.icon("brand")}</div>'
        '<div><p class="brand-title">SIS-SIMULATOR</p>'
        '<p class="brand-sub">ACADEMY · SISTER</p></div>'
        "</div>"
        '<nav aria-label="Ambiente">'
        '<div class="nav-label">Ambiente</div>'
        f'<div class="nav-group">{nav_env}</div>'
        "</nav>"
        '<nav aria-label="Laboratórios">'
        '<div class="nav-label">Laboratórios</div>'
        f'<div class="nav-group">{nav_labs}</div>'
        "</nav>"
        f"{mode_box}"
        '<div class="sidebar-foot">'
        "<strong>WORLDS-EXP00-A</strong>"
        "Catálogo único de mundos, contrato v2 e telemetria ao vivo na porta 8796, sem SIS-IDENTITY."
        "</div>"
        "</aside>"
        '<main class="workspace">'
        '<div class="topbar">'
        f'<div><h1 class="page-title">{esc(page_title)}</h1>'
        f'<p class="page-sub">{esc(subtitle)}</p></div>'
        f'<div class="topbar-actions">{top_actions}</div>'
        "</div>"
        '<div class="notice-bar">'
        "<span>Modo experimental local, sem autenticação. Use apenas dados fictícios; autodeclarações não equivalem a telemetria validada ou certificação operacional.</span>"
        f'<div style="display:flex;gap:6px;flex-wrap:wrap">'
        f'<span class="pill {mode_pill_cls}">Modo: {esc(mode_label)}</span>'
        '<span class="pill">Sem SIS-IDENTITY</span>'
        "</div>"
        "</div>"
        f"{flash}{body}"
        "</main>"
        "</div></body></html>"
    )


def render_dashboard(data, token, monitor_url):
    counts = data["summary"]["counts"]
    course_stats = data["summary"]["course_stats"]
    courses = data["courses"]
    modules = data["modules"]

    featured = courses[0] if courses else None
    if featured:
        f_stats = course_stats.get(featured["id"], {})
        f_pct = f_stats.get("progress_pct", 0)
        f_title = featured["title"]
        f_desc = featured.get("description") or "Fundamentos, procedimentos operacionais e missões práticas no simulador."
        f_meta = f'Progresso agregado da turma: {f_pct}% · {f_stats.get("enrolled_count", 0)} matrícula(s)'
    else:
        f_pct = 0
        f_title = "Operação de drones"
        f_desc = "Cadastre cursos, turmas e módulos práticos ou carregue o catálogo de demonstração para explorar o ambiente."
        f_meta = "Nenhum curso cadastrado ainda neste banco local."

    seed_banner = ""
    if counts["courses"] == 0:
        seed_banner = (
            '<section class="card">'
            '<div class="card-head"><h2>Início rápido com dados fictícios</h2>'
            '<span class="pill warn">Banco vazio</span></div>'
            "<p class=\"muted\">Popule 3 cursos, 2 turmas, 6 perfis fictícios, 8 módulos vinculados aos 6 cenários do Flight Lab e observações de exemplo.</p>"
            + form_box(token, "seed_demo", "", "Carregar dados fictícios de demonstração", next_path="/")
            + "</section>"
        )

    hero = (
        '<section class="hero-card">'
        "<div>"
        '<span class="hero-eyebrow">Curso de formação em destaque</span>'
        f"<h2>{esc(f_title)}</h2>"
        f"<p>{esc(f_desc)}</p>"
        f'<div class="progress-row"><span>{esc(f_meta)}</span><span class="mono">{f_pct}%</span></div>'
        f"{progress_bar(f_pct)}"
        '<div style="display:flex;gap:8px;flex-wrap:wrap;margin-top:14px">'
        '<a class="btn primary" href="/courses">Ver cursos e módulos</a>'
        '<a class="btn" href="/missions">Abrir laboratório de missões</a>'
        "</div>"
        "</div>"
        f'<div class="hero-art">{assets.HERO_SVG}</div>'
        "</section>"
    )

    kpis = (
        '<section class="kpi-grid">'
        f'<article class="kpi-card"><span class="kpi-value">{counts["courses"]}</span><span class="kpi-label">Cursos locais</span></article>'
        f'<article class="kpi-card"><span class="kpi-value">{counts["cohorts"]}</span><span class="kpi-label">Turmas</span></article>'
        f'<article class="kpi-card"><span class="kpi-value">{counts["students"]}</span><span class="kpi-label">Alunos fictícios</span></article>'
        f'<article class="kpi-card"><span class="kpi-value">{counts["modules"]}</span><span class="kpi-label">Módulos práticos</span></article>'
        f'<article class="kpi-card"><span class="kpi-value">{counts["missions"]}</span><span class="kpi-label">Missões no Flight Lab</span></article>'
        f'<article class="kpi-card"><span class="kpi-value">{counts["progress"]}</span><span class="kpi-label">Autodeclarações</span></article>'
        "</section>"
    )

    course_cards = []
    for c in courses[:4]:
        st = course_stats.get(c["id"], {})
        course_cards.append(
            '<li class="list-item">'
            f'<div><strong>{esc(c["title"])}</strong>'
            f'<div class="muted" style="font-size:0.8rem">{esc(c.get("level", "Operacional"))} · {int(c.get("workload_hours", 8))}h · '
            f'{st.get("modules_count", 0)} módulo(s) · {st.get("enrolled_count", 0)} matrícula(s)</div></div>'
            f'<span class="pill accent">{st.get("progress_pct", 0)}%</span>'
            "</li>"
        )
    courses_box = (
        '<section class="card">'
        '<div class="card-head"><h2>Cursos e turmas</h2><a href="/courses">Gerenciar →</a></div>'
        + (f'<ul class="list-clean">{"".join(course_cards)}</ul>' if course_cards else '<p class="muted">Nenhum curso cadastrado. Use a Administração ou o botão acima.</p>')
        + "</section>"
    )

    mission_highlights = [
        missions.MISSIONS[1],  # INSPECAO_FOTO
        missions.MISSIONS[2],  # VENTO_RTH
        missions.MISSIONS[3],  # FALHA_GNSS
    ]
    scen_counts = data["summary"]["scenario_counts"]
    mission_items = []
    for m in mission_highlights:
        mission_items.append(
            '<li class="list-item">'
            f'<div><strong>{esc(m["title"])}</strong>'
            f'<div class="muted" style="font-size:0.8rem">{esc(m["category"])} · {esc(m["conditions"]["wind"])}</div></div>'
            '<div class="action-row">'
            f'<span class="pill {esc(m["accent"])}">{scen_counts.get(m["code"], 0)} módulo(s)</span>'
            + form_box(token, "launch_mission", hidden("scenario", m["code"]), "Enviar ao Flight Lab", next_path="/", btn_class="btn")
            + "</div>"
            "</li>"
        )
    missions_box = (
        '<section class="card">'
        '<div class="card-head"><h2>Laboratório de missões</h2><a href="/missions">Catálogo completo →</a></div>'
        f'<ul class="list-clean">{"".join(mission_items)}</ul>'
        '<div style="margin-top:12px;display:flex;gap:8px;flex-wrap:wrap">'
        f'<a class="btn" href="{esc(monitor_url)}" target="_blank" rel="noopener noreferrer">Monitor RC 2 ↗</a>'
        '<a class="btn" href="/student">Ir para área do aluno</a>'
        "</div>"
        "</section>"
    )

    recent_progress = []
    stud_map = {s["id"]: s["alias"] for s in data["students"]}
    mod_map = {m["id"]: m for m in modules}
    for p in data["progress"][-6:][::-1]:
        m = mod_map.get(p["module_id"], {})
        recent_progress.append(
            '<li class="list-item">'
            f'<span><strong>{esc(stud_map.get(p["student_id"], "?"))}</strong> · {esc(m.get("title", "Módulo"))}</span>'
            f'<span class="pill ok">Autodeclarado · {esc(p.get("recorded_at", ""))}</span>'
            "</li>"
        )
    recent_box = (
        '<section class="card">'
        '<div class="card-head"><h2>Atividade recente (autodeclaração local)</h2><a href="/reports">Relatórios →</a></div>'
        + (f'<ul class="list-clean">{"".join(recent_progress)}</ul>' if recent_progress else '<p class="muted">Nenhuma atividade registrada ainda.</p>')
        + "</section>"
    )

    return seed_banner + hero + kpis + f'<div class="grid-2">{courses_box}{missions_box}</div>' + recent_box


def render_admin(data, token):
    courses, students, cohorts = data["courses"], data["students"], data["cohorts"]
    op_mode = data.get("mode", "local")
    mode_label, mode_pill_cls, _ = _mode_meta(op_mode)

    mode_buttons = "".join(
        form_box(
            token,
            "set_mode",
            hidden("mode", m_key),
            m_label,
            next_path="/admin",
            btn_class="btn primary" if op_mode == m_key else "btn",
        )
        for m_key, m_label, _, _ in _MODES_UI
    )
    mode_card = (
        '<section class="card">'
        '<div class="card-head">'
        "<h2>Modo de operação e ambiente de testes</h2>"
        f'<span class="pill {esc(mode_pill_cls)}">Ativo: {esc(mode_label)}</span>'
        "</div>"
        '<p class="muted"><strong>Demonstração:</strong> popula dados fictícios e abre inspeção guiada no Flight Lab. '
        '<strong>Curso:</strong> vincula a trilha curricular e módulos ao simulador. '
        '<strong>Game:</strong> ativa 5 anéis 3D, cronômetro, pontuação e medalhas. '
        '<strong>Local:</strong> ambiente livre para cadastros próprios no SQLite.</p>'
        f'<div class="action-row" style="margin-bottom:10px">{mode_buttons}</div>'
        '<div class="action-row">'
        + form_box(token, "reset_demo", "", "Restaurar dados de demonstração", next_path="/admin", btn_class="btn warn")
        + form_box(token, "clear_local", "", "Zerar banco e usar Modo Local", next_path="/admin", btn_class="btn danger")
        + "</div></section>"
    )

    co_opts = options(courses, "title")
    st_opts = options(students, "alias")
    coh_opts = options(
        [{"id": ch["id"], "label": f'{ch["name"]} ({next((c["title"] for c in courses if c["id"] == ch["course_id"]), "?")})'} for ch in cohorts],
        "label",
        empty_label="Sem turma vinculada",
    )
    scenarios = "".join(f'<option value="{esc(k)}">{esc(v)}</option>' for k, v in store.SCENARIOS.items())
    levels = "".join(f'<option value="{esc(lv)}">{esc(lv)}</option>' for lv in store.COURSE_LEVELS)
    coh_statuses = "".join(f'<option value="{esc(st)}">{esc(st)}</option>' for st in store.COHORT_STATUSES)

    c_course = (
        '<section class="card"><h2>Novo curso</h2>'
        + form_box(
            token,
            "course",
            text_field("title", "Título do curso")
            + text_field("description", "Descrição resumida", max_len=400, required=False)
            + select_field("level", "Nível", levels)
            + number_field("workload_hours", "Carga horária (h)", 12, 1, 400),
            "Criar curso",
            next_path="/admin",
        )
        + "</section>"
    )
    c_cohort = (
        '<section class="card"><h2>Nova turma</h2>'
        + form_box(
            token,
            "cohort",
            select_field("course", "Curso", co_opts)
            + text_field("name", "Nome da turma", placeholder="Ex.: Turma Piloto 2026-A")
            + text_field("period", "Período", max_len=60, required=False, placeholder="2026.1")
            + text_field("instructor", "Instrutor fictício", max_len=80, required=False)
            + select_field("status", "Situação", coh_statuses),
            "Criar turma",
            disabled=not courses,
            next_path="/admin",
        )
        + "</section>"
    )
    c_student = (
        '<section class="card"><h2>Aluno fictício</h2>'
        + form_box(
            token,
            "student",
            text_field("alias", "Apelido de teste", placeholder="Ex.: Piloto Demo 07"),
            "Cadastrar perfil",
            next_path="/admin",
        )
        + "</section>"
    )
    c_module = (
        '<section class="card"><h2>Novo módulo prático</h2>'
        + form_box(
            token,
            "module",
            select_field("course", "Curso", co_opts)
            + text_field("title", "Título do módulo")
            + select_field("scenario", "Cenário Flight Lab", scenarios)
            + text_field("summary", "Resumo pedagógico", max_len=400, required=False)
            + text_field("objective", "Objetivo operacional", max_len=400, required=False),
            "Criar módulo",
            disabled=not courses,
            next_path="/admin",
        )
        + "</section>"
    )
    c_enroll = (
        '<section class="card"><h2>Matrícula</h2>'
        + form_box(
            token,
            "enroll",
            select_field("student", "Aluno", st_opts)
            + select_field("course", "Curso", co_opts)
            + select_field("cohort", "Turma (opcional, deve pertencer ao curso)", coh_opts, required=False),
            "Matricular",
            disabled=not (courses and students),
            next_path="/admin",
        )
        + "</section>"
    )
    c_seed = (
        '<section class="card"><h2>Dados de demonstração</h2>'
        '<p class="muted">Popula cursos, turmas, módulos, perfis fictícios e autodeclarações sem sobrescrever registros existentes.</p>'
        + form_box(token, "seed_demo", "", "Carregar dados fictícios de demonstração", next_path="/admin", btn_class="btn warn")
        + "</section>"
    )

    counts = data["summary"]["counts"]
    summary_parts = [
        f'<section class="card"><div class="card-head"><h2>Registros locais</h2>'
        f'<span class="mono muted">{counts["courses"]} curso(s) · {counts["cohorts"]} turma(s) · {counts["students"]} perfil(is) · {counts["modules"]} módulo(s) · {counts["enrollments"]} matrícula(s)</span></div>'
    ]
    for c in courses:
        mods = [m for m in data["modules"] if m["course_id"] == c["id"]]
        e_count = sum(1 for e in data["enrollments"] if e["course_id"] == c["id"])
        summary_parts.append(
            f'<h3>{esc(c["title"])} <span class="pill">{esc(c.get("level", "Operacional"))} · {int(c.get("workload_hours", 8))}h</span></h3>'
            f'<p class="muted">{esc(c.get("description") or "Sem descrição.")} · {e_count} matrícula(s)</p>'
        )
        if mods:
            items = "".join(
                f'<li><strong>{esc(m["title"])}</strong> — <span class="pill accent">{esc(store.SCENARIOS.get(m["scenario"], m["scenario"]))}</span></li>'
                for m in mods
            )
            summary_parts.append(f'<ul class="list-clean">{items}</ul>')
    summary_parts.append("</section>")

    return (
        mode_card
        + f'<div class="grid-2">{c_course}{c_cohort}</div>'
        + f'<div class="grid-2">{c_student}{c_module}</div>'
        + f'<div class="grid-2">{c_enroll}{c_seed}</div>'
        + "".join(summary_parts)
    )


def render_courses(data, token):
    courses = data["courses"]
    modules = data["modules"]
    stats = data["summary"]["course_stats"]
    co_opts = options(courses, "title")
    scenarios = "".join(f'<option value="{esc(k)}">{esc(v)}</option>' for k, v in store.SCENARIOS.items())
    levels = "".join(f'<option value="{esc(lv)}">{esc(lv)}</option>' for lv in store.COURSE_LEVELS)

    cards = []
    for c in courses:
        st = stats.get(c["id"], {})
        mods = [m for m in modules if m["course_id"] == c["id"]]
        mod_html = "".join(
            '<li class="list-item">'
            f'<div><strong>{esc(m["title"])}</strong>'
            f'<div class="muted" style="font-size:0.8rem">{esc(m.get("objective") or m.get("summary") or "Prática em simulador")}</div></div>'
            f'<span class="pill accent">{esc(store.SCENARIOS.get(m["scenario"], m["scenario"]))}</span>'
            "</li>"
            for m in mods
        )
        cards.append(
            '<section class="card">'
            f'<div class="card-head"><h2>{esc(c["title"])}</h2>'
            f'<span class="pill">{esc(c.get("level", "Operacional"))} · {int(c.get("workload_hours", 8))}h</span></div>'
            f'<p class="muted">{esc(c.get("description") or "Curso experimental local.")}</p>'
            f'<div class="progress-row"><span>{st.get("enrolled_count", 0)} matrícula(s) · {st.get("modules_count", 0)} módulo(s)</span>'
            f'<span class="mono">{st.get("progress_pct", 0)}%</span></div>'
            f'{progress_bar(st.get("progress_pct", 0))}'
            + (f'<ul class="list-clean" style="margin-top:12px">{mod_html}</ul>' if mod_html else '<p class="muted" style="margin-top:10px">Sem módulos cadastrados neste curso.</p>')
            + "</section>"
        )

    forms = (
        '<div class="grid-2">'
        '<section class="card"><h2>Criar curso</h2>'
        + form_box(
            token,
            "course",
            text_field("title", "Título do curso")
            + text_field("description", "Descrição", max_len=400, required=False)
            + select_field("level", "Nível", levels)
            + number_field("workload_hours", "Carga horária (h)", 10, 1, 400),
            "Criar curso",
            next_path="/courses",
        )
        + "</section>"
        '<section class="card"><h2>Adicionar módulo</h2>'
        + form_box(
            token,
            "module",
            select_field("course", "Curso", co_opts)
            + text_field("title", "Título do módulo")
            + select_field("scenario", "Cenário Flight Lab", scenarios)
            + text_field("objective", "Objetivo operacional", max_len=400, required=False),
            "Criar módulo",
            disabled=not courses,
            next_path="/courses",
        )
        + "</section></div>"
    )
    list_block = "".join(cards) if cards else '<section class="card"><p class="muted">Nenhum curso cadastrado ainda.</p></section>'
    return list_block + forms


def render_cohorts(data, token):
    courses = data["courses"]
    cohorts = data["cohorts"]
    students = data["students"]
    enrollments = data["enrollments"]
    stats = data["summary"]["cohort_stats"]
    course_map = {c["id"]: c["title"] for c in courses}
    stud_map = {s["id"]: s["alias"] for s in students}

    cards = []
    for coh in cohorts:
        st = stats.get(coh["id"], {})
        roster = [stud_map.get(e["student_id"], "?") for e in enrollments if e.get("cohort_id") == coh["id"]]
        badge_cls = "ok" if coh.get("status") == "Ativa" else ("accent" if coh.get("status") == "Concluída" else "warn")
        roster_pills = "".join(f'<span class="pill">{esc(name)}</span>' for name in roster)
        cards.append(
            '<section class="card">'
            f'<div class="card-head"><h2>{esc(coh["name"])}</h2>'
            f'<span class="pill {badge_cls}">{esc(coh.get("status", "Ativa"))}</span></div>'
            f'<p class="muted">Curso: <strong>{esc(course_map.get(coh["course_id"], "?"))}</strong>'
            + (f' · Período: {esc(coh["period"])}' if coh.get("period") else "")
            + (f' · Instrutor: {esc(coh["instructor"])}' if coh.get("instructor") else "")
            + "</p>"
            f'<div class="progress-row"><span>{st.get("enrolled_count", 0)} aluno(s) na turma</span><span class="mono">{st.get("progress_pct", 0)}%</span></div>'
            f'{progress_bar(st.get("progress_pct", 0))}'
            + (f'<div style="display:flex;gap:6px;flex-wrap:wrap;margin-top:10px">{roster_pills}</div>' if roster_pills else '<p class="muted" style="margin-top:10px">Sem alunos matriculados nesta turma.</p>')
            + "</section>"
        )

    co_opts = options(courses, "title")
    st_opts = options(students, "alias")
    coh_opts = options(
        [{"id": ch["id"], "label": f'{ch["name"]} ({course_map.get(ch["course_id"], "?")})'} for ch in cohorts],
        "label",
        empty_label="Sem turma",
    )
    coh_statuses = "".join(f'<option value="{esc(s)}">{esc(s)}</option>' for s in store.COHORT_STATUSES)

    forms = (
        '<div class="grid-2">'
        '<section class="card"><h2>Nova turma</h2>'
        + form_box(
            token,
            "cohort",
            select_field("course", "Curso", co_opts)
            + text_field("name", "Nome da turma")
            + text_field("period", "Período", max_len=60, required=False, placeholder="2026.1")
            + text_field("instructor", "Instrutor", max_len=80, required=False)
            + select_field("status", "Situação", coh_statuses),
            "Criar turma",
            disabled=not courses,
            next_path="/cohorts",
        )
        + "</section>"
        '<section class="card"><h2>Matricular aluno em turma</h2>'
        + form_box(
            token,
            "enroll",
            select_field("student", "Aluno", st_opts)
            + select_field("course", "Curso", co_opts)
            + select_field("cohort", "Turma (do mesmo curso)", coh_opts, required=False),
            "Matricular",
            disabled=not (courses and students),
            next_path="/cohorts",
        )
        + "</section></div>"
    )
    list_block = "".join(cards) if cards else '<section class="card"><p class="muted">Nenhuma turma cadastrada ainda.</p></section>'
    return list_block + forms


def render_student(data, token, selected_id, monitor_url):
    rows = data["students"]
    selector = (
        '<section class="card">'
        '<div class="card-head"><h2>Área do aluno (demonstração)</h2><span class="pill">Isto não é login</span></div>'
        '<p class="muted">Selecione um perfil fictício para consultar cursos matriculados, atividades práticas e progresso autodeclarado.</p>'
        '<form class="form-inline" method="get" action="/student">'
        + select_field("id", "Perfil fictício", options(rows, "alias"))
        + f'<button type="submit" class="btn primary"{" disabled" if not rows else ""}>Abrir perfil</button>'
        "</form></section>"
    )

    person = next((r for r in rows if r["id"] == selected_id), None)
    if not person:
        return selector + '<section class="card"><p class="muted">Selecione um perfil existente ou cadastre um novo perfil na <a href="/admin">Administração</a>.</p></section>'

    enrolled = {e["course_id"]: e.get("cohort_id") for e in data["enrollments"] if e["student_id"] == selected_id}
    cohort_map = {ch["id"]: ch["name"] for ch in data["cohorts"]}
    done = {p["module_id"] for p in data["progress"] if p["student_id"] == selected_id}
    assess_by_mod = {}
    for a in data["assessments"]:
        if a["student_id"] == selected_id and a["module_id"] not in assess_by_mod:
            assess_by_mod[a["module_id"]] = a

    total_mods = sum(1 for m in data["modules"] if m["course_id"] in enrolled)
    done_mods = sum(1 for m in data["modules"] if m["course_id"] in enrolled and m["id"] in done)
    overall_pct = round(done_mods * 100 / total_mods) if total_mods else 0

    header_card = (
        '<section class="kpi-grid">'
        f'<article class="kpi-card"><span class="kpi-value" style="font-size:1.25rem">{esc(person["alias"])}</span><span class="kpi-label">Perfil fictício selecionado</span></article>'
        f'<article class="kpi-card"><span class="kpi-value">{len(enrolled)}</span><span class="kpi-label">Cursos matriculados</span></article>'
        f'<article class="kpi-card"><span class="kpi-value">{done_mods}/{total_mods}</span><span class="kpi-label">Módulos autodeclarados</span></article>'
        f'<article class="kpi-card"><span class="kpi-value">{overall_pct}%</span><span class="kpi-label">Progresso autodeclarado</span></article>'
        "</section>"
    )

    if not enrolled:
        return selector + header_card + '<section class="card"><p class="muted">Nenhuma matrícula registrada para este perfil.</p></section>'

    course_sections = []
    for c in data["courses"]:
        if c["id"] not in enrolled:
            continue
        coh_id = enrolled[c["id"]]
        coh_badge = f'<span class="pill accent">Turma: {esc(cohort_map[coh_id])}</span>' if coh_id in cohort_map else '<span class="pill">Sem turma</span>'
        mods = [m for m in data["modules"] if m["course_id"] == c["id"]]
        n = sum(1 for m in mods if m["id"] in done)
        pct = round(n * 100 / len(mods)) if mods else 0
        part = [
            '<section class="card">',
            f'<div class="card-head"><h2>{esc(c["title"])}</h2>{coh_badge}</div>',
            f'<div class="progress-row"><span>{n}/{len(mods)} módulos autodeclarados (sem nota ou horas de voo validadas)</span><span class="mono">{pct}%</span></div>',
            f'<progress aria-label="Progresso autodeclarado" value="{n}" max="{max(1, len(mods))}"></progress>',
        ]
        for m in mods:
            scen_label = store.SCENARIOS.get(m["scenario"], m["scenario"])
            is_done = m["id"] in done
            obs = assess_by_mod.get(m["id"])
            obs_html = ""
            if obs:
                obs_html = (
                    f'<p style="margin:6px 0 0;font-size:0.82rem"><span class="pill warn">{esc(obs["status"])}</span> '
                    f'<span class="muted">Observação do instrutor ({esc(obs["evaluator"])}): {esc(obs["note"] or "—")}</span></p>'
                )
            toggle_form = (
                form_box(token, "uncomplete", hidden("student", selected_id) + hidden("module", m["id"]), "Desmarcar realização", next_path=f"/student?id={selected_id}", btn_class="btn")
                if is_done
                else form_box(token, "complete", hidden("student", selected_id) + hidden("module", m["id"]), "Marcar como realizado (manual)", next_path=f"/student?id={selected_id}", btn_class="btn primary")
            )
            part.append(
                '<div class="list-item" style="margin-top:12px;align-items:flex-start">'
                '<div style="flex:1 1 340px">'
                f'<strong>{esc(m["title"])}</strong> '
                f'<span class="pill accent">{esc(scen_label)}</span> '
                + ('<span class="pill ok">Autodeclarado</span>' if is_done else '<span class="pill">Pendente</span>')
                + (f'<p class="muted" style="margin:6px 0 0;font-size:0.84rem">{esc(m["objective"] or m["summary"])}</p>' if (m.get("objective") or m.get("summary")) else "")
                + f'<p class="muted" style="margin:6px 0 0;font-size:0.82rem">Cenário no Flight Lab: <code>{esc(m["scenario"])}</code> · use <strong>Iniciar no Flight Lab</strong> ou o <a href="{esc(monitor_url)}" target="_blank" rel="noopener noreferrer">Monitor RC 2 ↗</a>.</p>'
                + obs_html
                + "</div>"
                '<div class="action-row">'
                + form_box(
                    token,
                    "launch_mission",
                    hidden("mode", "course") + hidden("scenario", m["scenario"]) + hidden("module", m["id"]) + hidden("student", selected_id),
                    "Iniciar no Flight Lab",
                    next_path=f"/student?id={selected_id}",
                    btn_class="btn",
                )
                + toggle_form
                + "</div>"
                "</div>"
            )
        part.append("</section>")
        course_sections.append("".join(part))

    return selector + header_card + "".join(course_sections)


def render_missions(data, token, monitor_url):
    scen_counts = data["summary"]["scenario_counts"]
    fstate = data.get("flight_state", {})
    active_scen = fstate.get("scenario", "LIVRE")
    mode_label = fstate.get("operation_mode_label", "LOCAL")
    cards = []
    for m in missions.MISSIONS:
        objs = "".join(f"<li>{esc(o)}</li>" for o in m["objectives"])
        cond = m["conditions"]
        is_active = m["code"] == active_scen
        active_pill = '<span class="pill ok">Ativa no Flight Lab</span>' if is_active else ""
        cards.append(
            '<article class="card">'
            f'<div class="card-head"><h2>{esc(m["title"])}</h2>'
            f'<div class="action-row">{active_pill}<span class="pill {esc(m["accent"])}">{esc(m["difficulty"])} · {int(m["duration_min"])} min</span></div></div>'
            f'<p class="muted" style="margin:0 0 8px">{esc(m["summary"])}</p>'
            '<div class="mission-meta">'
            f'<div><strong>Identificador Flight Lab:</strong> <code>{esc(m["code"])}</code> · {scen_counts.get(m["code"], 0)} módulo(s) vinculado(s)</div>'
            f'<div><strong>Vento:</strong> {esc(cond["wind"])} · <strong>GNSS:</strong> {esc(cond["gnss"])}</div>'
            f'<div><strong>Bateria:</strong> {esc(cond["battery"])} · <strong>Obstáculos:</strong> {esc(cond["obstacles"])}</div>'
            "</div>"
            f'<ul style="margin:8px 0;padding-left:18px;font-size:0.85rem">{objs}</ul>'
            f'<p class="muted" style="margin:8px 0 10px;font-size:0.78rem"><strong>Atalhos:</strong> {esc(m["shortcuts"])}</p>'
            + form_box(token, "launch_mission", hidden("scenario", m["code"]), "Iniciar no Flight Lab", next_path="/missions", btn_class="btn primary")
            + "</article>"
        )

    launch_box = (
        '<section class="card" id="flight-lab">'
        '<div class="card-head"><h2>Sincronização ativa com Flight Lab e Monitor RC 2</h2>'
        f'<span class="pill ok">ACADEMY → FLIGHT LAB · MODO {esc(mode_label)}</span></div>'
        '<p class="muted">Sincronização ativa via <code>http://127.0.0.1:8796/api/flight-state</code>. Ao clicar em <strong>Iniciar no Flight Lab</strong> ou trocar o modo de operação na barra lateral, o simulador aberto atualiza cenário, modo e objetivos no HUD automaticamente.</p>'
        '<div class="grid-2">'
        '<div class="mission-meta" style="margin:0">'
        "<strong>1. Executar Flight Lab + Bridge DJI RC 2</strong>"
        "<code>sis-simulator</code>"
        f'<span class="muted">Cenário selecionado no momento: <code>{esc(active_scen)}</code> ({esc(fstate.get("mission_title", "Voo livre"))}).</span>'
        "</div>"
        '<div class="mission-meta" style="margin:0">'
        "<strong>2. Abrir Monitor RC 2 local</strong>"
        f'<p style="margin:4px 0"><a class="btn primary" href="{esc(monitor_url)}" target="_blank" rel="noopener noreferrer">Abrir Monitor RC 2 ({esc(monitor_url)}) ↗</a></p>'
        '<span class="muted">No Monitor Web, confira os eixos, dials e controles operacionais do RC 2 em tempo real.</span>'
        "</div>"
        "</div></section>"
    )

    return launch_box + f'<div class="grid-2">{"".join(cards)}</div>'


def render_game(data, token, monitor_url):
    fstate = data.get("flight_state", {})
    op_mode = data.get("mode", "local")
    active_scen = fstate.get("scenario", "LIVRE")
    active_eid = fstate.get("experience_id", "")
    cat = worlds.load_catalog()

    rules_card = (
        '<section class="card">'
        '<div class="card-head"><h2>Regras da Arena Game 3D</h2>'
        f'<span class="pill {"ok" if op_mode == "game" else "warn"}">'
        f'{"MODO GAME ATIVO NO FLIGHT LAB" if op_mode == "game" else "Clique em Jogar para ativar o Modo Game"}'
        "</span></div>"
        '<p class="muted">Cada circuito abaixo configura o mundo, o vento e os portais 3D parametrizados no Flight Lab. Atravesse os anéis na ordem exata, capture fotos e pouse no Home Pad.</p>'
        '<div class="kpi-grid">'
        '<article class="kpi-card"><span class="kpi-value">+150</span><span class="kpi-label">Por checkpoint 3D</span></article>'
        '<article class="kpi-card"><span class="kpi-value">+50</span><span class="kpi-label">Por foto aérea (até 4)</span></article>'
        '<article class="kpi-card"><span class="kpi-value">+250</span><span class="kpi-label">Pouso no alvo (&lt;1.8m)</span></article>'
        '<article class="kpi-card"><span class="kpi-value">-150</span><span class="kpi-label">Penalidade por colisão</span></article>'
        "</div>"
        '<p class="muted" style="margin:0"><strong>Medalhas:</strong> proporcionais ao número de portais (padrão 5 anéis: Ouro &ge; 1000, Prata &ge; 700, Bronze &ge; 400; +2 pts por segundo restante).</p>'
        "</section>"
    )

    diff_meta = {
        "basic": ("ok", "Básico"),
        "intermediate": ("warn", "Intermediário"),
        "advanced": ("err", "Avançado"),
    }
    wind_names = {0: "Calmo (0 m/s)", 1: "Brisa (4 m/s)", 2: "Moderado (8 m/s)", 3: "Forte (12 m/s)"}

    game_exps = [
        e for e in cat["experiences"]
        if e.get("playable") and "game" in e.get("allowed_modes", [])
    ]
    exp_cards = []
    for e in game_exps:
        eid = e["experience_id"]
        badge_cls, diff_lbl = diff_meta.get(e.get("difficulty", "basic"), ("accent", e.get("difficulty", "")))
        n_cps = len(e.get("checkpoints", []))
        n_objs = len(e.get("objectives", []))
        dur_s = int(e.get("duration_s", 120))
        wind_lv = int((e.get("environment") or {}).get("wind_level", 0))
        is_live = op_mode == "game" and active_eid == eid
        goal_meta = f'<strong>Portais:</strong> {n_cps}' if n_cps else f'<strong>Objetivos:</strong> {n_objs}'
        exp_cards.append(
            '<article class="card">'
            f'<div class="card-head"><h2>{esc(e["title"])}</h2>'
            f'<span class="pill {badge_cls}">{esc(diff_lbl)}</span></div>'
            f'<p class="muted">{esc(e.get("summary", ""))}</p>'
            '<div class="mission-meta">'
            f'<div><strong>Mundo:</strong> <code>{esc(e["world_id"])}</code> · {goal_meta} · <strong>Tempo:</strong> {"Sem limite" if dur_s == 0 else f"{dur_s}s"}</div>'
            f'<div><strong>Vento:</strong> {esc(wind_names.get(wind_lv, str(wind_lv)))} · <strong>ID:</strong> <code>{esc(eid)}</code> (rev {int(e["revision"])})'
            + (' · <span class="pill ok">Ativo agora</span>' if is_live else "")
            + "</div></div>"
            '<div class="action-row">'
            + form_box(
                token,
                "launch_experience",
                hidden("mode", "game")
                + hidden("experience_id", eid)
                + text_field("pilot_alias", "Apelido no ranking local (opcional)", max_len=24, required=False, placeholder="Ex.: Piloto Anônimo"),
                "Jogar no Flight Lab",
                next_path="/game",
                btn_class="btn primary",
            )
            + f'<a class="btn" href="{esc(monitor_url)}" target="_blank" rel="noopener noreferrer">Monitor RC 2 ↗</a>'
            + "</div></article>"
        )

    circuits = [
        (
            "INSPECAO_FOTO",
            "Circuito Slalom & Torre (Brisa 4 m/s)",
            "ok",
            "Padrão",
            "Traçado clássico pelos 5 anéis ao redor da Torre de 14 m no campo original.",
        ),
        (
            "VENTO_RTH",
            "Desafio Vento Forte (12 m/s + rajadas)",
            "warn",
            "Difícil",
            "Cruze os 5 checkpoints compensando deriva lateral intensa e execute RTH/pouso de precisão.",
        ),
        (
            "FALHA_GNSS",
            "Sobrevivência ATTI (8 m/s sem GNSS)",
            "err",
            "Extremo",
            "Sem retenção de posição nem RTH: domine a inércia para atravessar os anéis e pousar no Home Pad.",
        ),
    ]

    legacy_cards = []
    for code, title, badge_cls, diff, desc in circuits:
        is_live = op_mode == "game" and not active_eid and active_scen == code
        legacy_cards.append(
            '<article class="card">'
            f'<div class="card-head"><h2>{esc(title)}</h2>'
            f'<span class="pill {badge_cls}">{esc(diff)}</span></div>'
            f'<p class="muted">{esc(desc)}</p>'
            f'<p class="muted" style="font-size:0.8rem">Cenário base: <code>{esc(code)}</code>'
            + (' · <span class="pill ok">Ativo agora</span>' if is_live else "")
            + "</p>"
            '<div class="action-row">'
            + form_box(
                token,
                "launch_mission",
                hidden("mode", "game") + hidden("scenario", code),
                "Jogar circuito clássico",
                next_path="/game",
                btn_class="btn",
            )
            + "</div></article>"
        )

    scores = data.get("game_scores", [])
    grouped = {}
    for sc in scores:
        key = (sc["experience_id"], int(sc.get("experience_revision", 1)), sc.get("assist_profile", "normal_gnss"))
        grouped.setdefault(key, []).append(sc)
    ranking_blocks = []
    for (g_eid, g_rev, g_assist), entries in grouped.items():
        rows = "".join(
            "<tr>"
            f'<td class="mono">#{idx + 1}</td>'
            f'<td>{esc(row["pilot_alias"])}</td>'
            f'<td class="mono">{int(row["score"])}</td>'
            f'<td class="mono">{float(row.get("duration_s", 0.0)):.1f}s</td>'
            f'<td><span class="pill">{esc(row.get("medal") or "CONCLUÍDO")}</span></td>'
            "</tr>"
            for idx, row in enumerate(entries[:10])
        )
        ranking_blocks.append(
            '<article class="card">'
            f'<div class="card-head"><h3><code>{esc(g_eid)}</code> · rev {g_rev}</h3>'
            f'<span class="pill accent">{esc(g_assist)}</span></div>'
            '<div class="table-wrap"><table><thead><tr>'
            "<th>Pos.</th><th>Piloto</th><th>Pontos</th><th>Tempo</th><th>Medalha</th>"
            f'</tr></thead><tbody>{rows}</tbody></table></div>'
            "</article>"
        )
    ranking_section = (
        '<h2 style="margin:18px 0 10px">Ranking local por experiência e revisão (opt-in)</h2>'
        + (f'<div class="grid-2">{"".join(ranking_blocks)}</div>' if ranking_blocks else '<section class="card"><p class="muted">Nenhuma pontuação concluída registrada ainda nesta estação.</p></section>')
    )

    return (
        rules_card
        + '<h2 style="margin:14px 0 10px">Desafios parametrizados (Arena, Pampa, Fazenda e Legado)</h2>'
        + f'<div class="grid-2">{"".join(exp_cards)}</div>'
        + ranking_section
        + '<h2 style="margin:18px 0 10px">Circuitos clássicos (Modo Legado)</h2>'
        + f'<div class="grid-3">{"".join(legacy_cards)}</div>'
    )


def _copilot_btn(token, kind, label, value="", message="", btn_class="btn", room_code=""):
    fields = hidden("kind", kind)
    if room_code:
        fields += hidden("room_code", room_code)
    fields += '<input type="hidden" class="target-player-input" name="target_player_id" value="ALL">'
    if value != "":
        fields += hidden("value", value)
    if message != "":
        fields += hidden("message", message)
    next_url = f"/copilot?room={room_code}" if room_code else "/copilot"
    return (
        '<form method="post" action="/action" class="copilot-ajax">'
        f'{hidden("csrf", token)}{hidden("action", "copilot_cmd")}{hidden("next", next_url)}{fields}'
        f'<button type="submit" class="{esc(btn_class)}">{esc(label)}</button>'
        "</form>"
    )


def render_copilot(data, token, monitor_url, active_room="", rooms_list=None):
    room_code = str(active_room or "").strip().upper()
    rooms_list = rooms_list if rooms_list is not None else []
    next_url = f"/copilot?room={room_code}" if room_code else "/copilot"
    metrics = [
        ("Cenário", "scenario"),
        ("Modo voo", "mode"),
        ("Altitude", "alt"),
        ("Velocidade", "speed"),
        ("Dist. Home", "dist"),
        ("Rumo", "heading"),
        ("Bateria", "battery"),
        ("GNSS / ATTI", "gnss"),
        ("Sinal O4", "signal"),
        ("Vento", "wind"),
        ("Gimbal / Zoom", "gimbal"),
        ("Mídia", "media"),
        ("Colisões", "collisions"),
    ]
    tel_cards = "".join(
        f'<div class="tel-item"><span class="tel-label">{esc(lbl)}</span>'
        f'<span class="tel-val" data-tel="{esc(key)}">—</span></div>'
        for lbl, key in metrics
    )

    world_opts = "".join(
        f'<option value="{w}">{w}</option>'
        for w in ("LEGACY", "ARENA", "PAMPA", "FARM")
    )
    room_pills = []
    for rm in rooms_list:
        rc = rm["room_code"]
        cls = "btn primary" if rc == room_code else "btn"
        room_pills.append(
            f'<a class="{cls}" href="/copilot?room={esc(rc)}">{esc(rc)} · {esc(rm["world_id"])} ({int(rm["online_count"])}/{int(rm["player_count"])} online)</a>'
        )
    room_exists = any(rm["room_code"] == room_code for rm in rooms_list)
    active_room_badge = (
        (
            f'<div class="room-code-banner">'
            f'<span class="room-code-badge">CÓDIGO DA SALA: <strong id="active-room-code">{esc(room_code)}</strong></span>'
            f'<button type="button" id="btn-copy-room-code" class="btn">Copiar código</button>'
            f'<a class="btn" href="/copilot">Sair da sala (Geral)</a>'
            f'</div>'
            if room_exists
            else f'<div class="room-code-banner"><span class="pill err">Sala {esc(room_code)} não encontrada</span><a class="btn" href="/copilot">Voltar ao Modo Geral</a></div>'
        )
        if room_code
        else '<span class="pill">Modo Geral (sem sala)</span>'
    )
    rooms_card = (
        '<section class="card">'
        '<div class="card-head">'
        '<h2>Salas Multiplayer (N Players)</h2>'
        f'{active_room_badge}'
        '</div>'
        '<div class="grid-2">'
        '<form method="post" action="/action" class="form-inline">'
        f'{hidden("csrf", token)}{hidden("action", "create_room")}{hidden("next", "/copilot")}'
        + text_field("room_name", "Nome da sala (opcional)", max_len=48, required=False, placeholder="Ex.: Arena Turma A")
        + select_field("world_id", "Mundo", world_opts)
        + '<button type="submit" class="btn primary">Criar sala</button>'
        '</form>'
        '<form method="get" action="/copilot" class="form-inline">'
        + text_field("room", "Entrar com código da sala", max_len=10, placeholder="Ex.: ABC123")
        + '<button type="submit" class="btn">Entrar na sala</button>'
        '</form>'
        '</div>'
        + (f'<div class="action-row" style="margin-top:10px"><span class="muted" style="font-size:0.8rem">Salas ativas:</span>{"".join(room_pills)}</div>' if room_pills else '<p class="muted" style="margin:8px 0 0;font-size:0.8rem">Nenhuma sala criada ainda. Crie uma sala para gerar um código compartilhável.</p>')
        + '</section>'
    )

    top_status = (
        '<section class="card">'
        '<div class="card-head">'
        '<div class="action-row">'
        '<span id="copilot-status" class="pill warn">AGUARDANDO FLIGHT LAB</span>'
        '<span id="copilot-game-line" class="pill">Modo Game inativo no Flight Lab</span>'
        '<span id="copilot-target-pill" class="pill accent">Controlando: TODOS</span>'
        "</div>"
        '<div class="action-row">'
        '<button type="button" id="copilot-audio-btn" class="btn">Som Co-Pilot: OFF</button>'
        f'<a class="btn" href="{esc(monitor_url)}" target="_blank" rel="noopener noreferrer">Monitor RC 2 ↗</a>'
        "</div>"
        "</div>"
        '<div id="copilot-player-bar" class="action-row" style="margin-bottom:8px"></div>'
        '<p id="copilot-warnings" class="muted" style="margin:0">Sem alertas críticos ativos.</p>'
        "</section>"
    )

    left_map = (
        '<section class="card">'
        '<div class="card-head"><h2>Mapa tático de deslocamento 2D</h2>'
        '<div class="action-row">'
        '<button type="button" class="btn" data-map-range="60">60m</button>'
        '<button type="button" class="btn primary" data-map-range="100">100m</button>'
        '<button type="button" class="btn" data-map-range="150">150m</button>'
        + _copilot_btn(token, "clear_trail", "Limpar rastro", btn_class="btn warn", room_code=room_code)
        + "</div></div>"
        f'<canvas id="copilot-map" class="map-canvas" width="680" height="460" data-room-code="{esc(room_code)}"></canvas>'
        '<p class="muted" style="margin:10px 0 0;font-size:0.8rem">Rastros individuais por cor em tempo real. Torre 14m (vermelho), cabos 8,5m (tracejado âmbar), anéis 3D estáticos e drones identificados por piloto.</p>'
        "</section>"
    )

    room_hidden = hidden("room_code", room_code) if room_code else ""
    target_hidden = '<input type="hidden" class="target-player-input" name="target_player_id" value="ALL">'
    wind_slider_form = (
        '<form method="post" action="/action" class="copilot-ajax slider-row">'
        f'{hidden("csrf", token)}{hidden("action", "copilot_cmd")}{hidden("next", next_url)}{hidden("kind", "wind_speed")}{room_hidden}{target_hidden}'
        '<label class="slider-control"><span>Vento (m/s)</span>'
        '<input type="range" id="cp-wind-range" min="0" max="25" step="0.5" value="4">'
        '<input type="number" id="cp-wind-num" name="value" min="0" max="25" step="0.5" value="4">'
        '</label>'
        '<button type="submit" class="btn">Aplicar vento</button>'
        '</form>'
    )
    bat_slider_form = (
        '<form method="post" action="/action" class="copilot-ajax slider-row">'
        f'{hidden("csrf", token)}{hidden("action", "copilot_cmd")}{hidden("next", next_url)}{hidden("kind", "battery")}{room_hidden}{target_hidden}'
        '<label class="slider-control"><span>Bateria (%)</span>'
        '<input type="range" id="cp-bat-range" min="0" max="100" step="1" value="100">'
        '<input type="number" id="cp-bat-num" name="value" min="0" max="100" step="1" value="100">'
        '</label>'
        '<button type="submit" class="btn warn">Aplicar bateria</button>'
        '</form>'
    )

    right_col = (
        '<div style="display:grid;gap:14px">'
        '<section class="card"><h2>Telemetria em tempo real</h2>'
        f'<div class="tel-grid">{tel_cards}</div>'
        "</section>"
        '<section class="card"><h2>Console de intervenção do Co-Pilot</h2>'
        '<form method="post" action="/action" class="copilot-ajax" style="margin-bottom:10px">'
        f'{hidden("csrf", token)}{hidden("action", "copilot_cmd")}{hidden("next", next_url)}{hidden("kind", "callout")}{room_hidden}{target_hidden}'
        '<div class="form-inline">'
        + text_field("message", "Aviso de rádio no HUD do piloto", max_len=120, placeholder="Ex.: Suba acima de 16m antes do RTH!")
        + '<button type="submit" class="btn primary">Enviar aviso</button>'
        "</div></form>"
        '<div class="action-row" style="margin-bottom:10px">'
        + _copilot_btn(token, "callout", "Suba p/ 16m", message="Co-Pilot: Suba acima de 16m para RTH!", room_code=room_code)
        + _copilot_btn(token, "callout", "Atenção Cabos", message="Co-Pilot: Atenção ao cabo aéreo à direita (8.5m)!", room_code=room_code)
        + _copilot_btn(token, "callout", "Retornar Home", message="Co-Pilot: Retorne e pouse no Home Pad.", room_code=room_code)
        + "</div>"
        '<p class="muted" style="margin:0 0 8px;font-size:0.8rem">Ajuste livre (barra ou digitação manual) para o piloto selecionado (direção do vento varia aleatoriamente quando ativo):</p>'
        f'<div style="display:grid;gap:8px;margin-bottom:10px">{wind_slider_form}{bat_slider_form}</div>'
        '<div class="action-row">'
        + _copilot_btn(token, "gnss", "Alternar GNSS/ATTI", btn_class="btn warn", room_code=room_code)
        + _copilot_btn(token, "signal_loss", "Perda O4 (6s)", btn_class="btn danger", room_code=room_code)
        + _copilot_btn(token, "rth", "Home (RTH)", btn_class="btn primary", room_code=room_code)
        + _copilot_btn(token, "pause", "Flight Pause", room_code=room_code)
        + _copilot_btn(token, "reset_drone", "Reset Drone", btn_class="btn danger", room_code=room_code)
        + "</div></section>"
        '<section class="card"><h2>Log de eventos</h2>'
        '<ul id="copilot-events" class="event-log"><li>Aguardando eventos do simulador...</li></ul>'
        "</section>"
        "</div>"
    )

    return rooms_card + top_status + f'<div class="copilot-grid">{left_map}{right_col}</div>' + '<script src="/copilot.js" defer></script>'


def render_worlds(data, token, monitor_url):
    cat = worlds.load_catalog()
    fstate = data.get("flight_state", {})
    active_wid = fstate.get("world_id", "LEGACY")
    active_eid = fstate.get("experience_id", "")
    cmd_short = (fstate.get("command_id") or "")[:8] or "—"

    s_state = str(fstate.get("session_state", "idle"))
    ack_labels = {
        "requested": ("warn", "enviado — aguardando confirmação do Flight Lab"),
        "deferred": ("warn", "deferred — aguardando pouso e desarme"),
        "loading": ("accent", "carregando mundo"),
        "ready": ("ok", "pronto no Flight Lab"),
        "running": ("ok", "voando"),
        "completed": ("ok", "concluído"),
        "timed_out": ("warn", "tempo esgotado"),
        "aborted": ("warn", "abortado"),
        "failed": ("err", "erro de carregamento"),
        "idle": ("muted", "ocioso"),
    }
    ack_cls, ack_txt = ack_labels.get(s_state, ("", s_state))

    status_strip = (
        '<section class="card">'
        '<div class="card-head"><h2>Sessão e contrato v2 ativos</h2>'
        f'<span class="pill accent">Contrato v{int(fstate.get("contract_version", 2))}</span></div>'
        '<div class="action-row">'
        f'<span class="pill ok">Mundo: <strong>{esc(active_wid)}</strong> (rev {int(fstate.get("world_revision", 1))})</span>'
        f'<span class="pill">Experiência: <code>{esc(active_eid or "livre/legado")}</code></span>'
        f'<span class="pill {ack_cls}">Flight Lab: {esc(ack_txt)}</span>'
        f'<span class="pill">CMD UUID: <code>{esc(cmd_short)}</code></span>'
        "</div>"
        '<p class="muted" style="margin:8px 0 0;font-size:0.82rem">Trocas de mundo ou experiência só ocorrem no Flight Lab com o drone em solo e desarmado (em voo ficam em estado <code>deferred</code>).</p>'
        "</section>"
    )

    world_cards = []
    for w in cat["worlds"]:
        wid = w["world_id"]
        playable = bool(w.get("playable"))
        is_active = wid == active_wid
        status_pill = (
            '<span class="pill ok">Disponível</span>'
            if w["status"] == "ready"
            else ('<span class="pill accent">Experimental</span>' if playable else '<span class="pill warn">Planejado / Indisponível</span>')
        )
        active_pill = '<span class="pill ok">Ativo</span>' if is_active else ""
        if playable:
            launch_btn = form_box(token, "launch_world", hidden("world_id", wid), "Carregar mundo no Flight Lab", next_path="/worlds", btn_class="btn primary")
        else:
            launch_btn = '<button type="button" class="btn" disabled>Planejado (indisponível)</button>'
        b_min = w["bounds_m"]["min"]
        b_max = w["bounds_m"]["max"]
        span_x = int(b_max[0] - b_min[0])
        span_z = int(b_max[2] - b_min[2])
        world_cards.append(
            '<article class="card">'
            f'<div class="card-head"><h2>{esc(w["title"])} <code>{esc(wid)}</code></h2>'
            f'<div class="action-row">{active_pill}{status_pill}</div></div>'
            f'<p class="muted">{esc(w.get("description", ""))}</p>'
            '<div class="mission-meta">'
            f'<div><strong>Área:</strong> {span_x} x {span_z} m · <strong>Rev:</strong> {int(w["revision"])}</div>'
            f'<div><strong>Capacidades:</strong> {esc(", ".join(w.get("capabilities", [])))}</div>'
            f'<div><strong>Cenários compatíveis:</strong> {esc(", ".join(w.get("compatible_scenarios", [])))}</div>'
            "</div>"
            f'<div class="action-row">{launch_btn}</div>'
            "</article>"
        )

    exp_cards = []
    for e in cat["experiences"]:
        eid = e["experience_id"]
        playable = bool(e.get("playable"))
        is_active = eid == active_eid
        pill = (
            '<span class="pill ok">Disponível</span>'
            if e["status"] == "ready"
            else ('<span class="pill accent">Experimental</span>' if playable else '<span class="pill warn">Planejado / Indisponível</span>')
        )
        act_pill = '<span class="pill ok">Em uso</span>' if is_active else ""
        if playable:
            btn = form_box(token, "launch_experience", hidden("experience_id", eid), "Iniciar experiência", next_path="/worlds", btn_class="btn primary")
        else:
            btn = '<button type="button" class="btn" disabled>Capacidades pendentes</button>'
        dur_lbl = "Sem limite" if int(e["duration_s"]) == 0 else f'{int(e["duration_s"])}s'
        cp_count = len(e.get("checkpoints", []))
        cp_meta = f' · <strong>Portais:</strong> {cp_count}' if cp_count else ""
        exp_cards.append(
            '<article class="card">'
            f'<div class="card-head"><h2>{esc(e["title"])}</h2>'
            f'<div class="action-row">{act_pill}{pill}</div></div>'
            f'<p class="muted">{esc(e.get("summary", ""))}</p>'
            '<div class="mission-meta">'
            f'<div><strong>ID:</strong> <code>{esc(eid)}</code> · <strong>Mundo:</strong> <code>{esc(e["world_id"])}</code></div>'
            f'<div><strong>Cenário:</strong> <code>{esc(e["scenario"])}</code> · <strong>Modos:</strong> {esc(", ".join(e["allowed_modes"]))} · <strong>Duração:</strong> {dur_lbl}{cp_meta}</div>'
            f'<div><strong>Requisitos:</strong> {esc(", ".join(e.get("requires", [])))}</div>'
            "</div>"
            f'<div class="action-row">{btn}</div>'
            "</article>"
        )

    return (
        status_strip
        + '<h2 style="margin:14px 0 10px">Biblioteca de Mundos</h2>'
        + f'<div class="grid-2">{"".join(world_cards)}</div>'
        + '<h2 style="margin:18px 0 10px">Catálogo de Experiências</h2>'
        + f'<div class="grid-2">{"".join(exp_cards)}</div>'
    )


def render_assessments(data, token):
    students = data["students"]
    modules = data["modules"]
    course_map = {c["id"]: c["title"] for c in data["courses"]}
    stud_map = {s["id"]: s["alias"] for s in students}
    mod_map = {m["id"]: m for m in modules}

    mod_opts = options(
        [{"id": m["id"], "label": f'{course_map.get(m["course_id"], "?")} — {m["title"]}'} for m in modules],
        "label",
    )
    st_opts = options(students, "alias")
    status_opts = "".join(f'<option value="{esc(s)}">{esc(s)}</option>' for s in store.ASSESSMENT_STATUSES)

    form_card = (
        '<section class="card">'
        '<div class="card-head"><h2>Registrar observação manual do instrutor</h2>'
        '<span class="pill warn">Registro manual · sem validação automática</span></div>'
        '<p class="muted">Autodeclarações do aluno e observações do instrutor são mantidas em tabelas distintas. Este registro não substitui avaliação prática real nem integra telemetria automática.</p>'
        + form_box(
            token,
            "assessment",
            select_field("student", "Aluno matriculado", st_opts)
            + select_field("module", "Módulo prático", mod_opts)
            + select_field("status", "Situação observada", status_opts)
            + text_field("evaluator", "Instrutor fictício", max_len=80, required=False, placeholder="Instrutor local")
            + text_field("note", "Observação operacional", max_len=400, required=False, placeholder="Ex.: manteve altitude RTH acima de 16 m"),
            "Registrar avaliação manual",
            disabled=not (students and modules),
            next_path="/assessments",
        )
        + "</section>"
    )

    rows_html = []
    for a in data["assessments"]:
        m = mod_map.get(a["module_id"], {})
        badge_cls = "ok" if "Aprovado" in a["status"] else ("warn" if "revisão" in a["status"] else "")
        rows_html.append(
            "<tr>"
            f'<td>{esc(stud_map.get(a["student_id"], "?"))}</td>'
            f'<td>{esc(course_map.get(m.get("course_id"), "?"))}</td>'
            f'<td>{esc(m.get("title", "?"))}</td>'
            f'<td><span class="pill {badge_cls}">{esc(a["status"])}</span></td>'
            f'<td>{esc(a.get("note") or "—")}</td>'
            f'<td>{esc(a.get("evaluator") or "Instrutor local")}</td>'
            f'<td class="mono muted">{esc(a.get("recorded_at", ""))}</td>'
            "</tr>"
        )

    table_card = (
        '<section class="card"><div class="card-head"><h2>Histórico de avaliações manuais</h2>'
        f'<span class="mono muted">{len(rows_html)} registro(s)</span></div>'
        + (
            '<div class="table-wrap"><table><thead><tr>'
            "<th>Aluno</th><th>Curso</th><th>Módulo</th><th>Situação</th><th>Observação</th><th>Instrutor</th><th>Data</th>"
            f'</tr></thead><tbody>{"".join(rows_html)}</tbody></table></div>'
            if rows_html
            else '<p class="muted">Nenhuma avaliação manual registrada até o momento.</p>'
        )
        + "</section>"
    )
    return form_card + table_card


def render_reports(data):
    courses = data["courses"]
    cohorts = data["cohorts"]
    students = data["students"]
    modules = data["modules"]
    enrollments = data["enrollments"]
    done_pairs = {(p["student_id"], p["module_id"]) for p in data["progress"]}
    course_stats = data["summary"]["course_stats"]
    cohort_stats = data["summary"]["cohort_stats"]
    course_map = {c["id"]: c["title"] for c in courses}
    cohort_map = {ch["id"]: ch["name"] for ch in cohorts}

    latest_assess = {}
    for a in data["assessments"]:
        key = (a["student_id"], a["module_id"])
        if key not in latest_assess:
            latest_assess[key] = a["status"]

    student_rows = []
    stud_map = {s["id"]: s for s in students}
    for e in enrollments:
        s = stud_map.get(e["student_id"])
        if not s:
            continue
        c_mods = [m for m in modules if m["course_id"] == e["course_id"]]
        n_done = sum(1 for m in c_mods if (e["student_id"], m["id"]) in done_pairs)
        pct = round(n_done * 100 / len(c_mods)) if c_mods else 0
        assess_list = [latest_assess[(e["student_id"], m["id"])] for m in c_mods if (e["student_id"], m["id"]) in latest_assess]
        assess_label = assess_list[0] if assess_list else "Sem observação manual"
        student_rows.append(
            "<tr>"
            f'<td><a href="/student?id={s["id"]}">{esc(s["alias"])}</a></td>'
            f'<td>{esc(course_map.get(e["course_id"], "?"))}</td>'
            f'<td>{esc(cohort_map.get(e.get("cohort_id"), "—"))}</td>'
            f'<td class="mono">{n_done}/{len(c_mods)}</td>'
            f'<td class="mono">{pct}%</td>'
            f'<td>{esc(assess_label)}</td>'
            "</tr>"
        )

    course_rows = "".join(
        "<tr>"
        f'<td>{esc(c["title"])}</td>'
        f'<td class="mono">{course_stats[c["id"]]["modules_count"]}</td>'
        f'<td class="mono">{course_stats[c["id"]]["enrolled_count"]}</td>'
        f'<td class="mono">{course_stats[c["id"]]["progress_pct"]}%</td>'
        "</tr>"
        for c in courses
    )

    cohort_rows = "".join(
        "<tr>"
        f'<td>{esc(ch["name"])}</td>'
        f'<td>{esc(course_map.get(ch["course_id"], "?"))}</td>'
        f'<td>{esc(ch.get("status", "Ativa"))}</td>'
        f'<td class="mono">{cohort_stats[ch["id"]]["enrolled_count"]}</td>'
        f'<td class="mono">{cohort_stats[ch["id"]]["progress_pct"]}%</td>'
        "</tr>"
        for ch in cohorts
    )

    export_card = (
        '<section class="card">'
        '<div class="card-head"><h2>Exportação e impressão local</h2>'
        '<div class="action-row">'
        '<a class="btn primary" href="/reports.csv">Baixar relatório CSV</a>'
        '<a class="btn" href="/sessions.json">Exportar sessões JSON</a>'
        '</div></div>'
        '<p class="muted">Relatório consolidado apenas com registros locais experimentais (autodeclarações, observações manuais e resumos simulados). Use Ctrl+P no navegador para salvar em PDF.</p>'
        "</section>"
    )

    sess_rows = []
    for s in data.get("flight_sessions", []):
        ftime = f'{float(s.get("flight_time_s") or 0.0):.1f}s' if s.get("final_state") else "—"
        cols = str(int(s.get("collisions") or 0)) if s.get("final_state") else "—"
        sess_rows.append(
            "<tr>"
            f'<td><code>{esc(s["session_id"][:8])}</code></td>'
            f'<td>{esc(s["operation_mode"])}</td>'
            f'<td><code>{esc(s["world_id"])}</code></td>'
            f'<td><code>{esc(s.get("experience_id") or s["scenario"])}</code></td>'
            f'<td><span class="pill">{esc(s["state"])}</span></td>'
            f'<td class="mono">{esc(ftime)}</td>'
            f'<td class="mono">{esc(cols)}</td>'
            "</tr>"
        )
    t_sessions = (
        '<section class="card"><div class="card-head"><h2>Sessões recentes do Flight Lab (proveniência simulada)</h2>'
        f'<span class="mono muted">Schema v{int(data.get("schema_version", 2))}</span></div>'
        + (
            '<div class="table-wrap"><table><thead><tr>'
            "<th>Sessão</th><th>Modo</th><th>Mundo</th><th>Experiência/Cenário</th><th>Estado</th><th>Tempo voo</th><th>Colisões</th>"
            f'</tr></thead><tbody>{"".join(sess_rows)}</tbody></table></div>'
            if sess_rows
            else '<p class="muted">Nenhuma sessão de simulador registrada ainda.</p>'
        )
        + "</section>"
    )

    t_courses = (
        '<section class="card"><h2>Resumo por curso</h2>'
        + (f'<div class="table-wrap"><table><thead><tr><th>Curso</th><th>Módulos</th><th>Matrículas</th><th>Progresso médio</th></tr></thead><tbody>{course_rows}</tbody></table></div>' if course_rows else '<p class="muted">Sem cursos cadastrados.</p>')
        + "</section>"
    )
    t_cohorts = (
        '<section class="card"><h2>Resumo por turma</h2>'
        + (f'<div class="table-wrap"><table><thead><tr><th>Turma</th><th>Curso</th><th>Situação</th><th>Alunos</th><th>Progresso</th></tr></thead><tbody>{cohort_rows}</tbody></table></div>' if cohort_rows else '<p class="muted">Sem turmas cadastradas.</p>')
        + "</section>"
    )
    t_students = (
        '<section class="card"><h2>Acompanhamento por matrícula</h2>'
        + (f'<div class="table-wrap"><table><thead><tr><th>Aluno</th><th>Curso</th><th>Turma</th><th>Autodeclarações</th><th>Progresso</th><th>Última avaliação manual</th></tr></thead><tbody>{"".join(student_rows)}</tbody></table></div>' if student_rows else '<p class="muted">Sem matrículas registradas.</p>')
        + "</section>"
    )
    return export_card + f'<div class="grid-2">{t_courses}{t_cohorts}</div>' + t_students + t_sessions


def _csv_safe(value):
    text = str(value)
    if text and text[0] in ("=", "+", "-", "@", "\t", "\r"):
        return "'" + text
    return text


def render_reports_csv(data):
    courses = {c["id"]: c["title"] for c in data["courses"]}
    cohorts = {ch["id"]: ch["name"] for ch in data["cohorts"]}
    students = {s["id"]: s["alias"] for s in data["students"]}
    modules = data["modules"]
    done_pairs = {(p["student_id"], p["module_id"]) for p in data["progress"]}

    latest_assess = {}
    for a in data["assessments"]:
        key = (a["student_id"], a["module_id"])
        if key not in latest_assess:
            latest_assess[key] = a["status"]

    buf = io.StringIO()
    writer = csv.writer(buf)
    writer.writerow(["student_alias", "course_title", "cohort_name", "modules_total", "self_declared_done", "progress_pct", "latest_assessment"])
    for e in data["enrollments"]:
        c_mods = [m for m in modules if m["course_id"] == e["course_id"]]
        n_done = sum(1 for m in c_mods if (e["student_id"], m["id"]) in done_pairs)
        pct = round(n_done * 100 / len(c_mods)) if c_mods else 0
        assess_list = [latest_assess[(e["student_id"], m["id"])] for m in c_mods if (e["student_id"], m["id"]) in latest_assess]
        writer.writerow([
            _csv_safe(students.get(e["student_id"], "?")),
            _csv_safe(courses.get(e["course_id"], "?")),
            _csv_safe(cohorts.get(e.get("cohort_id"), "")),
            len(c_mods),
            n_done,
            pct,
            _csv_safe(assess_list[0] if assess_list else ""),
        ])
    return buf.getvalue()
