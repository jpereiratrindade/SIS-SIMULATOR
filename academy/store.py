"""Local synthetic-data registry for SIS-SIMULATOR Academy. No auth or verified flight telemetry."""
import sqlite3
import uuid
from contextlib import contextmanager
from pathlib import Path

from . import worlds
from .missions import MISSIONS, MISSIONS_BY_CODE, SCENARIOS

COURSE_LEVELS = ("Introdutório", "Operacional", "Avançado")
COHORT_STATUSES = ("Planejada", "Ativa", "Concluída")
ASSESSMENT_STATUSES = ("Aprovado (manual)", "Em revisão", "Pendente")
OPERATION_MODES = ("demo", "course", "game", "local")
MODE_LABELS = {
    "demo": "DEMONSTRAÇÃO",
    "course": "CURSO",
    "game": "GAME",
    "local": "LOCAL",
}

SCHEMA = """
CREATE TABLE IF NOT EXISTS settings(
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS courses(
    id INTEGER PRIMARY KEY,
    title TEXT NOT NULL UNIQUE,
    description TEXT NOT NULL DEFAULT '',
    level TEXT NOT NULL DEFAULT 'Operacional',
    workload_hours INTEGER NOT NULL DEFAULT 8
);
CREATE TABLE IF NOT EXISTS cohorts(
    id INTEGER PRIMARY KEY,
    course_id INTEGER NOT NULL REFERENCES courses(id),
    name TEXT NOT NULL,
    period TEXT NOT NULL DEFAULT '',
    instructor TEXT NOT NULL DEFAULT '',
    status TEXT NOT NULL DEFAULT 'Ativa',
    UNIQUE(course_id, name)
);
CREATE TABLE IF NOT EXISTS students(
    id INTEGER PRIMARY KEY,
    alias TEXT NOT NULL UNIQUE
);
CREATE TABLE IF NOT EXISTS modules(
    id INTEGER PRIMARY KEY,
    course_id INTEGER NOT NULL REFERENCES courses(id),
    title TEXT NOT NULL,
    scenario TEXT NOT NULL,
    summary TEXT NOT NULL DEFAULT '',
    objective TEXT NOT NULL DEFAULT '',
    UNIQUE(course_id, title)
);
CREATE TABLE IF NOT EXISTS enrollments(
    student_id INTEGER NOT NULL REFERENCES students(id),
    course_id INTEGER NOT NULL REFERENCES courses(id),
    cohort_id INTEGER REFERENCES cohorts(id),
    PRIMARY KEY(student_id, course_id)
);
CREATE TABLE IF NOT EXISTS progress(
    student_id INTEGER NOT NULL REFERENCES students(id),
    module_id INTEGER NOT NULL REFERENCES modules(id),
    recorded_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY(student_id, module_id)
);
CREATE TABLE IF NOT EXISTS assessments(
    id INTEGER PRIMARY KEY,
    student_id INTEGER NOT NULL REFERENCES students(id),
    module_id INTEGER NOT NULL REFERENCES modules(id),
    status TEXT NOT NULL,
    note TEXT NOT NULL DEFAULT '',
    evaluator TEXT NOT NULL DEFAULT 'Instrutor local',
    recorded_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
"""

_MIGRATIONS = {
    "courses": [
        ("description", "TEXT NOT NULL DEFAULT ''"),
        ("level", "TEXT NOT NULL DEFAULT 'Operacional'"),
        ("workload_hours", "INTEGER NOT NULL DEFAULT 8"),
    ],
    "modules": [
        ("summary", "TEXT NOT NULL DEFAULT ''"),
        ("objective", "TEXT NOT NULL DEFAULT ''"),
    ],
    "enrollments": [
        ("cohort_id", "INTEGER REFERENCES cohorts(id)"),
    ],
}


@contextmanager
def connection(path):
    db = sqlite3.connect(path, timeout=5)
    db.row_factory = sqlite3.Row
    db.execute("PRAGMA foreign_keys=ON")
    try:
        with db:
            yield db
    finally:
        db.close()


def _migrate(db):
    for table, columns in _MIGRATIONS.items():
        existing = {row["name"] for row in db.execute(f"PRAGMA table_info({table})")}
        for col_name, col_def in columns:
            if col_name not in existing:
                db.execute(f"ALTER TABLE {table} ADD COLUMN {col_name} {col_def}")


def initialize(path):
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    with connection(path) as db:
        db.executescript(SCHEMA)
        _migrate(db)


def _get_mode(db):
    row = db.execute("SELECT value FROM settings WHERE key='operation_mode'").fetchone()
    if row and row["value"] in OPERATION_MODES:
        return row["value"]
    return "local"


def _set_mode(db, mode):
    if mode not in OPERATION_MODES:
        raise ValueError("Modo de operação inválido.")
    db.execute(
        "INSERT INTO settings(key, value) VALUES ('operation_mode', ?) "
        "ON CONFLICT(key) DO UPDATE SET value=excluded.value",
        (mode,),
    )


def _clear_all(db):
    for table in ("assessments", "progress", "enrollments", "modules", "cohorts", "students", "courses"):
        db.execute(f"DELETE FROM {table}")


def get_operation_mode(path):
    with connection(path) as db:
        return _get_mode(db)


def _get_setting(db, key, default=""):
    row = db.execute("SELECT value FROM settings WHERE key=?", (key,)).fetchone()
    return row["value"] if row else default


def _set_setting(db, key, value):
    db.execute(
        "INSERT INTO settings(key, value) VALUES (?, ?) "
        "ON CONFLICT(key) DO UPDATE SET value=excluded.value",
        (key, str(value)),
    )


def _bump_command_seq(db):
    try:
        seq = int(_get_setting(db, "command_seq", "0"))
    except ValueError:
        seq = 0
    seq += 1
    _set_setting(db, "command_seq", str(seq))
    return seq


def _set_flight_mission(
    db,
    scenario,
    title="",
    goal="",
    course_title="",
    student_alias="",
    world_id=None,
    experience_id=None,
    duration_s=None,
):
    if scenario not in SCENARIOS:
        raise ValueError("Cenário inválido.")
    mission = MISSIONS_BY_CODE[scenario]

    cat = worlds.load_catalog()
    chosen_wid = (world_id if world_id is not None else _get_setting(db, "active_world_id", "LEGACY")).strip() or "LEGACY"
    w_obj = cat["worlds_by_id"].get(chosen_wid)
    if not w_obj or not w_obj["playable"]:
        raise ValueError("Mundo inválido ou indisponível.")
    if scenario not in w_obj["compatible_scenarios"]:
        if world_id is None:
            chosen_wid = "LEGACY"
            w_obj = cat["worlds_by_id"]["LEGACY"]
        else:
            raise ValueError("Cenário incompatível com o mundo selecionado.")

    chosen_eid = str(experience_id if experience_id is not None else "").strip()
    exp_rev = 0
    if chosen_eid:
        e_obj = cat["experiences_by_id"].get(chosen_eid)
        if not e_obj or not e_obj["playable"] or e_obj["world_id"] != chosen_wid:
            raise ValueError("Experiência inválida ou indisponível para este mundo.")
        exp_rev = int(e_obj["revision"])
        if duration_s is None:
            duration_s = int(e_obj["duration_s"])

    cmd_id = str(uuid.uuid4())
    sess_id = str(uuid.uuid4())
    _set_setting(db, "active_scenario", scenario)
    _set_setting(db, "active_mission_title", title or mission["title"])
    _set_setting(db, "active_mission_goal", goal or mission["summary"])
    _set_setting(db, "active_course_title", course_title)
    _set_setting(db, "active_student_alias", student_alias)
    _set_setting(db, "active_world_id", chosen_wid)
    _set_setting(db, "active_world_revision", str(w_obj["revision"]))
    _set_setting(db, "active_experience_id", chosen_eid)
    _set_setting(db, "active_experience_revision", str(exp_rev))
    _set_setting(db, "active_command_id", cmd_id)
    _set_setting(db, "active_session_id", sess_id)
    _set_setting(db, "active_session_state", "requested")
    if duration_s is not None:
        dur_int = int(duration_s)
        _set_setting(db, "game_time_limit_s", "0" if dur_int <= 0 else str(max(30, dur_int)))
    return _bump_command_seq(db)


def _activate_demo_mission(db):
    return _set_flight_mission(
        db,
        "INSPECAO_FOTO",
        title="Demonstração · Inspeção e fotografia",
        goal="Modo Demonstração ativo — torre 14m, vento brisa 4 m/s; pratique Gimbal, Foto (K) e RTH (H).",
        course_title="Operação de drones",
        student_alias="Piloto Demo 01",
    )


def _activate_mode_preset(db, mode):
    if mode == "demo":
        if db.execute("SELECT COUNT(*) AS n FROM courses").fetchone()["n"] == 0:
            _seed_demo(db)
        _activate_demo_mission(db)
    elif mode == "course":
        mod = db.execute(
            "SELECT m.title, m.scenario, m.objective, m.summary, c.title AS course_title "
            "FROM modules m JOIN courses c ON c.id=m.course_id ORDER BY m.id LIMIT 1"
        ).fetchone()
        stu = db.execute("SELECT alias FROM students ORDER BY id LIMIT 1").fetchone()
        stu_alias = stu["alias"] if stu else ""
        if mod:
            _set_flight_mission(
                db,
                mod["scenario"],
                title=mod["title"],
                goal=mod["objective"] or mod["summary"] or "",
                course_title=mod["course_title"],
                student_alias=stu_alias,
            )
        else:
            _set_flight_mission(
                db,
                "LIVRE",
                title="Modo Curso (sem módulos)",
                goal="Cadastre um curso/módulo ou carregue demonstração para iniciar a trilha.",
                student_alias=stu_alias,
            )
    elif mode == "game":
        _set_flight_mission(
            db,
            "INSPECAO_FOTO",
            title="Circuito 3D · 5 Checkpoints",
            goal="Passe pelos 5 anéis luminosos 3D, capture fotos (+50 pts) e pouse no Home Pad!",
            course_title="Arena Game SISTER",
            student_alias="",
        )
    else:
        _set_flight_mission(
            db,
            "LIVRE",
            title="Voo livre (Modo Local)",
            goal="Modo Local ativo — pratique livremente ou envie qualquer missão pelo Academy.",
        )


def _get_flight_state(db):
    mode = _get_mode(db)
    scenario = _get_setting(db, "active_scenario", "LIVRE")
    if scenario not in SCENARIOS:
        scenario = "LIVRE"
    default_mission = MISSIONS_BY_CODE[scenario]
    try:
        seq = int(_get_setting(db, "command_seq", "0"))
    except ValueError:
        seq = 0
    try:
        time_limit = int(_get_setting(db, "game_time_limit_s", "120"))
    except ValueError:
        time_limit = 120

    cat = worlds.load_catalog()
    wid = _get_setting(db, "active_world_id", "LEGACY") or "LEGACY"
    w_obj = cat["worlds_by_id"].get(wid)
    if not w_obj or not w_obj["playable"]:
        wid = "LEGACY"
        w_obj = cat["worlds_by_id"]["LEGACY"]
    eid = _get_setting(db, "active_experience_id", "")
    e_obj = cat["experiences_by_id"].get(eid) if eid else None
    if eid and (not e_obj or not e_obj["playable"]):
        eid = ""
        e_obj = None

    return {
        "status": "ok",
        "version": "WORLDS-EXP00-D",
        "operation_mode": mode,
        "operation_mode_label": MODE_LABELS.get(mode, "LOCAL"),
        "game_time_limit_s": time_limit,
        "command_seq": seq,
        "scenario": scenario,
        "mission_title": _get_setting(db, "active_mission_title", default_mission["title"]) or default_mission["title"],
        "mission_goal": _get_setting(db, "active_mission_goal", default_mission["summary"]) or default_mission["summary"],
        "course_title": _get_setting(db, "active_course_title", ""),
        "student_alias": _get_setting(db, "active_student_alias", ""),
        "contract_version": 2,
        "command_id": _get_setting(db, "active_command_id", ""),
        "session_id": _get_setting(db, "active_session_id", ""),
        "world_id": wid,
        "world_revision": int(w_obj["revision"]),
        "experience_id": eid,
        "experience_revision": int(e_obj["revision"]) if e_obj else 0,
        "session_state": _get_setting(db, "active_session_state", "idle"),
    }


def get_flight_state(path):
    with connection(path) as db:
        return _get_flight_state(db)


def label(value, max_len=120):
    value = str(value).strip()
    if not 1 <= len(value) <= max_len:
        raise ValueError(f"Informe um texto de 1 a {max_len} caracteres.")
    return value


def optional_text(value, max_len=400, default=""):
    text = str(value if value is not None else default).strip()
    if len(text) > max_len:
        raise ValueError(f"Texto excede o limite de {max_len} caracteres.")
    return text


def positive(value):
    n = int(value)
    if n <= 0:
        raise ValueError("Identificador inválido.")
    return n


def _seed_demo(db):
    demo_courses = [
        (
            "Operação de drones",
            "Fundamentos de decolagem, procedimentos operacionais, inspeção visual e missões práticas no Flight Lab.",
            "Operacional",
            16,
        ),
        (
            "Mapeamento e inspeção aérea",
            "Captura fotográfica com gimbal e zoom, planejamento de sobreposição e leitura de obstáculos verticais.",
            "Operacional",
            12,
        ),
        (
            "Contingências e voo visual (VLOS)",
            "Resposta a vento forte, modo ATTI sem GNSS, gestão de bateria crítica e orientação nose-in.",
            "Avançado",
            14,
        ),
    ]
    for title, desc, level, hours in demo_courses:
        db.execute(
            "INSERT OR IGNORE INTO courses(title, description, level, workload_hours) VALUES (?,?,?,?)",
            (title, desc, level, hours),
        )

    course_ids = {r["title"]: r["id"] for r in db.execute("SELECT id, title FROM courses")}

    demo_cohorts = [
        ("Operação de drones", "Turma Piloto 2026-A", "2026.1", "Instrutor Teste A", "Ativa"),
        ("Contingências e voo visual (VLOS)", "Turma Avançada 2026-B", "2026.1", "Instrutor Teste B", "Ativa"),
    ]
    for c_title, name, period, inst, status in demo_cohorts:
        cid = course_ids.get(c_title)
        if cid:
            db.execute(
                "INSERT OR IGNORE INTO cohorts(course_id, name, period, instructor, status) VALUES (?,?,?,?,?)",
                (cid, name, period, inst, status),
            )
    cohort_ids = {(r["course_id"], r["name"]): r["id"] for r in db.execute("SELECT id, course_id, name FROM cohorts")}

    demo_students = [
        "Piloto Demo 01",
        "Piloto Demo 02",
        "Piloto Demo 03",
        "Piloto Demo 04",
        "Piloto Demo 05",
        "Piloto Demo 06",
    ]
    for alias in demo_students:
        db.execute("INSERT OR IGNORE INTO students(alias) VALUES (?)", (alias,))
    student_ids = {r["alias"]: r["id"] for r in db.execute("SELECT id, alias FROM students")}

    demo_modules = [
        ("Operação de drones", "Módulo 01 · Familiarização e pairado", "LIVRE",
         "Decolagem, controle de altitude/rumo e pouso de precisão no Home Pad.",
         "Executar CSC e manter pairado estável em modo Normal."),
        ("Operação de drones", "Módulo 02 · Inspeção e fotografia", "INSPECAO_FOTO",
         "Aproximação à torre de 14 m e captura de registros fotográficos.",
         "Registrar fotos sem acionar colisão e usando sensores APAS."),
        ("Operação de drones", "Módulo 03 · Vento forte e RTH", "VENTO_RTH",
         "Planejamento de altitude segura de retorno sob rajadas de 12 m/s.",
         "Configurar RTH acima dos obstáculos e monitorar reserva energética."),
        ("Mapeamento e inspeção aérea", "Módulo 01 · Fotografia técnica com gimbal", "INSPECAO_FOTO",
         "Uso de Dial L para ângulos de -90° a +30° e Dial R para zoom.",
         "Produzir imagens limpas com metadados de posição e altitude."),
        ("Mapeamento e inspeção aérea", "Módulo 02 · Orientação em campo", "VLOS_NOSE_IN",
         "Navegação visual e enquadramento com câmera fixa em solo.",
         "Retornar ao Home Pad com comandos espelhados controlados."),
        ("Contingências e voo visual (VLOS)", "Módulo 01 · Contingência GNSS (ATTI)", "FALHA_GNSS",
         "Pilotagem sem retenção automática de posição sob vento moderado.",
         "Compensar deriva lateral manualmente e pousar em segurança."),
        ("Contingências e voo visual (VLOS)", "Módulo 02 · Bateria crítica", "BATERIA_CRITICA",
         "Decisão entre Smart RTH e pouso preventivo abaixo de 25%.",
         "Evitar pouso descontrolado mantendo desvio lateral antes dos 10%."),
        ("Contingências e voo visual (VLOS)", "Módulo 03 · Circuito VLOS Nose-In", "VLOS_NOSE_IN",
         "Aproximação frontal contínua guiada por Radar Home/VLOS.",
         "Completar pouso alinhado dentro de 1,8 m do marcador Home."),
    ]
    for c_title, m_title, scen, summ, obj in demo_modules:
        cid = course_ids.get(c_title)
        if cid:
            db.execute(
                "INSERT OR IGNORE INTO modules(course_id, title, scenario, summary, objective) VALUES (?,?,?,?,?)",
                (cid, m_title, scen, summ, obj),
            )
    module_ids = {(r["course_id"], r["title"]): r["id"] for r in db.execute("SELECT id, course_id, title FROM modules")}

    c1 = course_ids["Operação de drones"]
    c2 = course_ids["Mapeamento e inspeção aérea"]
    c3 = course_ids["Contingências e voo visual (VLOS)"]
    coh1 = cohort_ids.get((c1, "Turma Piloto 2026-A"))
    coh3 = cohort_ids.get((c3, "Turma Avançada 2026-B"))

    demo_enrollments = [
        ("Piloto Demo 01", c1, coh1),
        ("Piloto Demo 02", c1, coh1),
        ("Piloto Demo 03", c1, coh1),
        ("Piloto Demo 04", c1, coh1),
        ("Piloto Demo 04", c2, None),
        ("Piloto Demo 05", c3, coh3),
        ("Piloto Demo 06", c3, coh3),
    ]
    for alias, cid, coh_id in demo_enrollments:
        sid = student_ids.get(alias)
        if sid:
            db.execute(
                "INSERT OR IGNORE INTO enrollments(student_id, course_id, cohort_id) VALUES (?,?,?)",
                (sid, cid, coh_id),
            )

    demo_progress = [
        ("Piloto Demo 01", c1, "Módulo 01 · Familiarização e pairado"),
        ("Piloto Demo 01", c1, "Módulo 02 · Inspeção e fotografia"),
        ("Piloto Demo 02", c1, "Módulo 01 · Familiarização e pairado"),
        ("Piloto Demo 02", c1, "Módulo 02 · Inspeção e fotografia"),
        ("Piloto Demo 02", c1, "Módulo 03 · Vento forte e RTH"),
        ("Piloto Demo 03", c1, "Módulo 01 · Familiarização e pairado"),
        ("Piloto Demo 04", c1, "Módulo 01 · Familiarização e pairado"),
        ("Piloto Demo 04", c1, "Módulo 02 · Inspeção e fotografia"),
        ("Piloto Demo 05", c3, "Módulo 01 · Contingência GNSS (ATTI)"),
    ]
    for alias, cid, m_title in demo_progress:
        sid = student_ids.get(alias)
        mid = module_ids.get((cid, m_title))
        if sid and mid:
            db.execute(
                "INSERT OR IGNORE INTO progress(student_id, module_id) VALUES (?,?)",
                (sid, mid),
            )

    existing_assess = db.execute("SELECT COUNT(*) AS n FROM assessments").fetchone()["n"]
    if existing_assess == 0:
        demo_assessments = [
            ("Piloto Demo 01", c1, "Módulo 01 · Familiarização e pairado", "Aprovado (manual)",
             "Pouso estável no heliponto em observação assistida.", "Instrutor Teste A"),
            ("Piloto Demo 02", c1, "Módulo 03 · Vento forte e RTH", "Em revisão",
             "Ajustar altitude de RTH acima de 16 m na próxima prática.", "Instrutor Teste A"),
            ("Piloto Demo 05", c3, "Módulo 01 · Contingência GNSS (ATTI)", "Aprovado (manual)",
             "Boa compensação de deriva lateral em 8 m/s.", "Instrutor Teste B"),
        ]
        for alias, cid, m_title, status, note, evaluator in demo_assessments:
            sid = student_ids.get(alias)
            mid = module_ids.get((cid, m_title))
            if sid and mid:
                db.execute(
                    "INSERT INTO assessments(student_id, module_id, status, note, evaluator) VALUES (?,?,?,?,?)",
                    (sid, mid, status, note, evaluator),
                )


def apply(path, action, form):
    with connection(path) as db:
        if action == "course":
            level = (form.get("level") or "Operacional").strip()
            if level not in COURSE_LEVELS:
                raise ValueError("Nível de curso inválido.")
            raw_hours = (form.get("workload_hours") or "8").strip()
            hours = int(raw_hours)
            if not 1 <= hours <= 400:
                raise ValueError("Carga horária deve ficar entre 1 e 400 horas.")
            desc = optional_text(form.get("description", ""), max_len=400)
            db.execute(
                "INSERT INTO courses(title, description, level, workload_hours) VALUES (?,?,?,?)",
                (label(form["title"]), desc, level, hours),
            )
        elif action == "student":
            db.execute("INSERT INTO students(alias) VALUES (?)", (label(form["alias"]),))
        elif action == "module":
            scenario = form["scenario"]
            if scenario not in SCENARIOS:
                raise ValueError("Cenário inválido.")
            summary = optional_text(form.get("summary", ""), max_len=400)
            objective = optional_text(form.get("objective", ""), max_len=400)
            db.execute(
                "INSERT INTO modules(course_id, title, scenario, summary, objective) VALUES (?,?,?,?,?)",
                (positive(form["course"]), label(form["title"]), scenario, summary, objective),
            )
        elif action == "cohort":
            status = (form.get("status") or "Ativa").strip()
            if status not in COHORT_STATUSES:
                raise ValueError("Situação de turma inválida.")
            period = optional_text(form.get("period", ""), max_len=60)
            instructor = optional_text(form.get("instructor", ""), max_len=80)
            db.execute(
                "INSERT INTO cohorts(course_id, name, period, instructor, status) VALUES (?,?,?,?,?)",
                (positive(form["course"]), label(form["name"]), period, instructor, status),
            )
        elif action == "enroll":
            student_id = positive(form["student"])
            course_id = positive(form["course"])
            raw_cohort = str(form.get("cohort") or "").strip()
            cohort_id = None
            if raw_cohort:
                cohort_id = positive(raw_cohort)
                row = db.execute("SELECT course_id FROM cohorts WHERE id=?", (cohort_id,)).fetchone()
                if not row or row["course_id"] != course_id:
                    raise ValueError("Turma não pertence ao curso selecionado.")
            db.execute(
                "INSERT INTO enrollments(student_id, course_id, cohort_id) VALUES (?,?,?)",
                (student_id, course_id, cohort_id),
            )
        elif action == "complete":
            student, module = positive(form["student"]), positive(form["module"])
            ok = db.execute(
                "SELECT 1 FROM enrollments e JOIN modules m ON m.course_id=e.course_id WHERE e.student_id=? AND m.id=?",
                (student, module),
            ).fetchone()
            if not ok:
                raise ValueError("Atividade fora da matrícula.")
            db.execute(
                "INSERT OR IGNORE INTO progress(student_id, module_id) VALUES (?,?)",
                (student, module),
            )
        elif action == "uncomplete":
            student, module = positive(form["student"]), positive(form["module"])
            ok = db.execute(
                "SELECT 1 FROM enrollments e JOIN modules m ON m.course_id=e.course_id WHERE e.student_id=? AND m.id=?",
                (student, module),
            ).fetchone()
            if not ok:
                raise ValueError("Atividade fora da matrícula.")
            db.execute(
                "DELETE FROM progress WHERE student_id=? AND module_id=?",
                (student, module),
            )
        elif action == "assessment":
            student, module = positive(form["student"]), positive(form["module"])
            status = (form.get("status") or "").strip()
            if status not in ASSESSMENT_STATUSES:
                raise ValueError("Situação de avaliação inválida.")
            ok = db.execute(
                "SELECT 1 FROM enrollments e JOIN modules m ON m.course_id=e.course_id WHERE e.student_id=? AND m.id=?",
                (student, module),
            ).fetchone()
            if not ok:
                raise ValueError("Aluno não matriculado no curso deste módulo.")
            note = optional_text(form.get("note", ""), max_len=400)
            evaluator = optional_text(form.get("evaluator", ""), max_len=80) or "Instrutor local"
            db.execute(
                "INSERT INTO assessments(student_id, module_id, status, note, evaluator) VALUES (?,?,?,?,?)",
                (student, module, status, note, evaluator),
            )
        elif action == "seed_demo":
            _seed_demo(db)
            _set_mode(db, "demo")
            _activate_mode_preset(db, "demo")
        elif action == "set_mode":
            mode = (form.get("mode") or "").strip()
            _set_mode(db, mode)
            _activate_mode_preset(db, mode)
        elif action == "reset_demo":
            _clear_all(db)
            _seed_demo(db)
            _set_mode(db, "demo")
            _activate_mode_preset(db, "demo")
        elif action == "clear_local":
            _clear_all(db)
            _set_mode(db, "local")
            _set_flight_mission(
                db,
                "LIVRE",
                title="Voo livre (Modo Local)",
                goal="Banco limpo em Modo Local — selecione ou cadastre seus cursos e missões.",
            )
        elif action == "launch_mission":
            scenario = (form.get("scenario") or "").strip()
            if scenario not in SCENARIOS:
                raise ValueError("Cenário inválido.")
            req_mode = (form.get("mode") or "").strip()
            if req_mode:
                _set_mode(db, req_mode)
            mission = MISSIONS_BY_CODE[scenario]
            title = mission["title"]
            goal = mission["objectives"][0] if mission.get("objectives") else mission["summary"]
            course_title = "Arena Game SISTER" if req_mode == "game" else ""
            student_alias = ""
            raw_mod = str(form.get("module") or "").strip()
            if raw_mod:
                row = db.execute(
                    "SELECT m.title, m.objective, m.summary, c.title AS course_title "
                    "FROM modules m JOIN courses c ON c.id=m.course_id WHERE m.id=?",
                    (positive(raw_mod),),
                ).fetchone()
                if row:
                    title = row["title"]
                    goal = row["objective"] or row["summary"] or goal
                    course_title = row["course_title"]
            raw_stu = str(form.get("student") or "").strip()
            if raw_stu:
                row = db.execute("SELECT alias FROM students WHERE id=?", (positive(raw_stu),)).fetchone()
                if row:
                    student_alias = row["alias"]
            _set_flight_mission(db, scenario, title=title, goal=goal, course_title=course_title, student_alias=student_alias)
        elif action == "launch_world":
            wid = (form.get("world_id") or "").strip()
            w_obj = worlds.get_world(wid)
            if not w_obj or not w_obj["playable"]:
                raise ValueError("Mundo inválido ou indisponível.")
            scen = (form.get("scenario") or "").strip()
            if not scen:
                scen = "LIVRE" if "LIVRE" in w_obj["compatible_scenarios"] else w_obj["compatible_scenarios"][0]
            if scen not in w_obj["compatible_scenarios"]:
                raise ValueError("Cenário incompatível com o mundo.")
            req_mode = (form.get("mode") or "").strip()
            if req_mode:
                _set_mode(db, req_mode)
            _set_flight_mission(
                db,
                scen,
                title=f'{w_obj["title"]} · {scen}',
                goal=w_obj.get("description") or MISSIONS_BY_CODE[scen]["summary"],
                world_id=wid,
                experience_id="",
            )
        elif action == "launch_experience":
            eid = (form.get("experience_id") or "").strip()
            e_obj = worlds.get_experience(eid)
            if not e_obj or not e_obj["playable"]:
                raise ValueError("Experiência inválida ou indisponível.")
            req_mode = (form.get("mode") or "").strip()
            chosen_mode = req_mode or e_obj["allowed_modes"][0]
            if chosen_mode not in e_obj["allowed_modes"]:
                raise ValueError("Modo não permitido para esta experiência.")
            _set_mode(db, chosen_mode)
            _set_flight_mission(
                db,
                e_obj["scenario"],
                title=e_obj["title"],
                goal=e_obj.get("summary") or MISSIONS_BY_CODE[e_obj["scenario"]]["summary"],
                course_title="Arena Game SISTER" if chosen_mode == "game" else "",
                world_id=e_obj["world_id"],
                experience_id=e_obj["experience_id"],
                duration_s=e_obj["duration_s"],
            )
        else:
            raise ValueError("Operação inválida.")


def _build_summary(data):
    courses = data["courses"]
    cohorts = data["cohorts"]
    students = data["students"]
    modules = data["modules"]
    enrollments = data["enrollments"]
    progress = data["progress"]
    assessments = data["assessments"]

    modules_by_course = {}
    for m in modules:
        modules_by_course.setdefault(m["course_id"], []).append(m)

    done_pairs = {(p["student_id"], p["module_id"]) for p in progress}

    course_stats = {}
    for c in courses:
        c_mods = modules_by_course.get(c["id"], [])
        c_enrolls = [e for e in enrollments if e["course_id"] == c["id"]]
        possible = len(c_mods) * len(c_enrolls)
        completed = sum(
            1
            for e in c_enrolls
            for m in c_mods
            if (e["student_id"], m["id"]) in done_pairs
        )
        pct = round(completed * 100 / possible) if possible else 0
        course_stats[c["id"]] = {
            "modules_count": len(c_mods),
            "enrolled_count": len(c_enrolls),
            "completed_count": completed,
            "possible_count": possible,
            "progress_pct": pct,
        }

    cohort_stats = {}
    for coh in cohorts:
        c_mods = modules_by_course.get(coh["course_id"], [])
        coh_enrolls = [e for e in enrollments if e.get("cohort_id") == coh["id"]]
        possible = len(c_mods) * len(coh_enrolls)
        completed = sum(
            1
            for e in coh_enrolls
            for m in c_mods
            if (e["student_id"], m["id"]) in done_pairs
        )
        pct = round(completed * 100 / possible) if possible else 0
        cohort_stats[coh["id"]] = {
            "enrolled_count": len(coh_enrolls),
            "modules_count": len(c_mods),
            "completed_count": completed,
            "possible_count": possible,
            "progress_pct": pct,
        }

    scenario_counts = {m["code"]: 0 for m in MISSIONS}
    for m in modules:
        if m["scenario"] in scenario_counts:
            scenario_counts[m["scenario"]] += 1

    return {
        "counts": {
            "courses": len(courses),
            "cohorts": len(cohorts),
            "students": len(students),
            "modules": len(modules),
            "enrollments": len(enrollments),
            "progress": len(progress),
            "assessments": len(assessments),
            "missions": len(MISSIONS),
        },
        "course_stats": course_stats,
        "cohort_stats": cohort_stats,
        "scenario_counts": scenario_counts,
    }


def catalog(path):
    with connection(path) as db:
        data = {
            name: [dict(r) for r in db.execute(f"SELECT * FROM {name} ORDER BY {order}")]
            for name, order in [
                ("courses", "id"),
                ("cohorts", "id"),
                ("students", "id"),
                ("modules", "id"),
                ("enrollments", "student_id, course_id"),
                ("progress", "student_id, module_id"),
                ("assessments", "id DESC"),
            ]
        }
        mode = _get_mode(db)
        data["mode"] = mode
        data["flight_state"] = _get_flight_state(db)
        data["summary"] = _build_summary(data)
        data["summary"]["operation_mode"] = mode
        return data
