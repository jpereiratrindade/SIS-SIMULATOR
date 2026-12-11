"""SISTER-aligned stylesheet and inline SVG illustrations for SIS-SIMULATOR Academy."""

CSS = """
:root {
  --bg: #0b0f14;
  --sidebar: #0e141c;
  --surface: #121821;
  --surface-2: #17202c;
  --surface-3: #1c2836;
  --border: #233042;
  --border-strong: #32455d;
  --text: #e6edf5;
  --muted: #8ea0b5;
  --accent: #38bdf8;
  --accent-soft: rgba(56, 189, 248, 0.16);
  --ok: #22c55e;
  --ok-soft: rgba(34, 197, 94, 0.16);
  --warn: #f59e0b;
  --warn-soft: rgba(245, 158, 11, 0.16);
  --err: #ef4444;
  --err-soft: rgba(239, 68, 68, 0.16);
  --mono: ui-monospace, "JetBrains Mono", "Fira Code", SFMono-Regular, Menlo, Consolas, monospace;
  --sans: system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
}

* { box-sizing: border-box; }

html, body {
  margin: 0;
  padding: 0;
  background: radial-gradient(circle at top right, #131e2c 0%, var(--bg) 52%);
  color: var(--text);
  font-family: var(--sans);
  min-height: 100%;
  line-height: 1.5;
}

a {
  color: var(--accent);
  text-decoration: none;
}

a:hover { text-decoration: underline; }

a:focus-visible,
button:focus-visible,
input:focus-visible,
select:focus-visible,
textarea:focus-visible {
  outline: 3px solid #fbbf24;
  outline-offset: 2px;
}

.app-shell {
  display: flex;
  min-height: 100vh;
}

.sidebar {
  width: 260px;
  flex-shrink: 0;
  background: var(--sidebar);
  border-right: 1px solid var(--border);
  padding: 20px 14px;
  display: flex;
  flex-direction: column;
  gap: 18px;
}

.brand-lockup {
  display: flex;
  align-items: center;
  gap: 11px;
  padding: 6px 10px 12px;
  border-bottom: 1px solid var(--border);
}

.brand-mark {
  width: 34px;
  height: 34px;
  border-radius: 10px;
  background: linear-gradient(135deg, #0284c7, #0f766e);
  display: grid;
  place-items: center;
  color: #f8fafc;
  flex-shrink: 0;
  box-shadow: 0 4px 14px rgba(56, 189, 248, 0.25);
}

.brand-title {
  margin: 0;
  font-size: 0.96rem;
  font-weight: 700;
  letter-spacing: 0.03em;
}

.brand-sub {
  margin: 2px 0 0;
  font-size: 0.72rem;
  color: var(--accent);
  font-family: var(--mono);
}

.nav-group {
  display: flex;
  flex-direction: column;
  gap: 4px;
}

.nav-label {
  padding: 0 10px 4px;
  font-size: 0.68rem;
  font-weight: 700;
  letter-spacing: 0.08em;
  color: var(--muted);
  text-transform: uppercase;
}

.nav-link {
  display: flex;
  align-items: center;
  gap: 10px;
  padding: 9px 12px;
  border-radius: 9px;
  font-size: 0.88rem;
  font-weight: 550;
  color: var(--muted);
  border: 1px solid transparent;
  transition: background-color 110ms ease, color 110ms ease, border-color 110ms ease;
}

.nav-link:hover {
  background: var(--surface-2);
  color: var(--text);
  text-decoration: none;
}

.nav-link.active {
  background: var(--accent-soft);
  color: #bae6fd;
  border-color: rgba(56, 189, 248, 0.35);
}

.nav-link svg {
  width: 17px;
  height: 17px;
  flex-shrink: 0;
}

.sidebar-foot {
  padding: 10px;
  border-radius: 10px;
  background: var(--surface);
  border: 1px solid var(--border);
  font-size: 0.73rem;
  color: var(--muted);
}

.mode-box {
  margin-top: auto;
  padding: 10px;
  border-radius: 10px;
  background: var(--surface);
  border: 1px solid var(--border);
  display: grid;
  gap: 8px;
}

.mode-head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 6px;
  font-size: 0.72rem;
  font-weight: 700;
  text-transform: uppercase;
  letter-spacing: 0.05em;
  color: var(--muted);
}

.mode-toggle {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 6px;
}

.mode-toggle form {
  margin: 0;
}

.mode-btn {
  width: 100%;
  padding: 6px 8px;
  border-radius: 7px;
  border: 1px solid var(--border-strong);
  background: var(--surface-2);
  color: var(--muted);
  font: inherit;
  font-size: 0.78rem;
  font-weight: 600;
  cursor: pointer;
}

.mode-btn:hover {
  border-color: var(--accent);
  color: var(--text);
}

.mode-btn.active {
  background: var(--accent-soft);
  border-color: var(--accent);
  color: #bae6fd;
}

.mode-btn.demo-active {
  background: var(--warn-soft);
  border-color: var(--warn);
  color: #fde68a;
}

.mode-btn.course-active {
  background: var(--accent-soft);
  border-color: var(--accent);
  color: #bae6fd;
}

.mode-btn.game-active {
  background: var(--ok-soft);
  border-color: var(--ok);
  color: #bbf7d0;
}

.mode-btn.local-active {
  background: rgba(148, 163, 184, 0.16);
  border-color: #94a3b8;
  color: #e2e8f0;
}

.mode-help {
  margin: 0;
  font-size: 0.71rem;
  line-height: 1.35;
  color: var(--muted);
}

.sidebar-foot strong {
  display: block;
  color: var(--text);
  margin-bottom: 2px;
}

.workspace {
  flex: 1;
  min-width: 0;
  padding: 22px 26px 36px;
  max-width: 1480px;
}

.topbar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 12px;
  margin-bottom: 14px;
}

.page-title {
  margin: 0;
  font-size: 1.55rem;
  font-weight: 700;
  letter-spacing: -0.01em;
}

.page-sub {
  margin: 3px 0 0;
  font-size: 0.88rem;
  color: var(--muted);
}

.topbar-actions {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
}

.notice-bar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 10px;
  padding: 10px 14px;
  margin-bottom: 16px;
  background: var(--surface);
  border: 1px solid var(--border);
  border-left: 4px solid var(--warn);
  border-radius: 10px;
  font-size: 0.82rem;
  color: #d6e1ec;
}

.flash-ok {
  padding: 10px 14px;
  margin-bottom: 16px;
  background: var(--ok-soft);
  border: 1px solid rgba(34, 197, 94, 0.4);
  border-radius: 10px;
  font-size: 0.85rem;
  color: #bbf7d0;
}

.kpi-grid {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(155px, 1fr));
  gap: 12px;
  margin-bottom: 16px;
}

.kpi-card {
  background: var(--surface);
  border: 1px solid var(--border);
  border-radius: 12px;
  padding: 14px 16px;
  display: flex;
  flex-direction: column;
  gap: 4px;
}

.kpi-value {
  font-family: var(--mono);
  font-size: 1.75rem;
  font-weight: 750;
  line-height: 1.1;
}

.kpi-label {
  font-size: 0.8rem;
  color: var(--muted);
}

.hero-card {
  display: grid;
  grid-template-columns: 1.35fr 1fr;
  gap: 18px;
  align-items: center;
  background: linear-gradient(135deg, #121c29 0%, #152434 100%);
  border: 1px solid var(--border-strong);
  border-radius: 14px;
  padding: 18px 20px;
  margin-bottom: 16px;
}

.hero-eyebrow {
  font-family: var(--mono);
  font-size: 0.72rem;
  letter-spacing: 0.08em;
  text-transform: uppercase;
  color: var(--accent);
}

.hero-card h2 {
  margin: 4px 0 8px;
  font-size: 1.28rem;
}

.hero-card p {
  margin: 0 0 12px;
  color: #c7d5e4;
  font-size: 0.9rem;
}

.hero-art {
  width: 100%;
  border-radius: 10px;
  overflow: hidden;
  border: 1px solid var(--border);
  background: #0d151f;
}

.hero-art svg {
  display: block;
  width: 100%;
  height: auto;
}

.grid-2 {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 14px;
  margin-bottom: 16px;
}

.grid-3 {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 14px;
  margin-bottom: 16px;
}

.card {
  background: var(--surface);
  border: 1px solid var(--border);
  border-radius: 12px;
  padding: 16px 18px;
  margin-bottom: 14px;
}

.grid-2 .card,
.grid-3 .card {
  margin-bottom: 0;
}

.card-head {
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  gap: 10px;
  margin-bottom: 12px;
}

.card-head h2,
.card-head h3 {
  margin: 0;
  font-size: 1.02rem;
}

.muted { color: var(--muted); }
.mono { font-family: var(--mono); }

.pill {
  display: inline-flex;
  align-items: center;
  gap: 5px;
  padding: 3px 9px;
  border-radius: 999px;
  font-size: 0.73rem;
  font-weight: 600;
  border: 1px solid var(--border);
  background: var(--surface-2);
  color: var(--text);
}

.pill.accent { color: #bae6fd; background: var(--accent-soft); border-color: rgba(56, 189, 248, 0.4); }
.pill.ok { color: #bbf7d0; background: var(--ok-soft); border-color: rgba(34, 197, 94, 0.4); }
.pill.warn { color: #fde68a; background: var(--warn-soft); border-color: rgba(245, 158, 11, 0.4); }
.pill.err { color: #fecaca; background: var(--err-soft); border-color: rgba(239, 68, 68, 0.4); }

.btn {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: 6px;
  padding: 8px 13px;
  border-radius: 8px;
  border: 1px solid var(--border-strong);
  background: var(--surface-2);
  color: var(--text);
  font: inherit;
  font-size: 0.84rem;
  font-weight: 600;
  cursor: pointer;
}

.btn:hover {
  border-color: var(--accent);
  text-decoration: none;
}

.btn.primary {
  background: #075985;
  border-color: var(--accent);
  color: #f8fafc;
}

.btn.warn {
  background: rgba(245, 158, 11, 0.16);
  border-color: rgba(245, 158, 11, 0.5);
  color: #fde68a;
}

.btn.danger {
  background: rgba(239, 68, 68, 0.15);
  border-color: rgba(239, 68, 68, 0.5);
  color: #fecaca;
}

.btn:disabled {
  opacity: 0.5;
  cursor: default;
}

.action-row {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
  align-items: center;
}

.action-row form {
  display: inline-flex;
  margin: 0;
}

form {
  display: grid;
  gap: 10px;
}

.form-inline {
  display: flex;
  flex-wrap: wrap;
  gap: 10px;
  align-items: end;
}

.form-inline label { flex: 1 1 220px; }

label {
  display: grid;
  gap: 5px;
  font-size: 0.82rem;
  color: var(--muted);
}

input, select, textarea {
  font: inherit;
  font-size: 0.88rem;
  padding: 8px 10px;
  border: 1px solid var(--border-strong);
  border-radius: 8px;
  background: #0d131b;
  color: var(--text);
  min-width: 0;
}

textarea { resize: vertical; min-height: 64px; }

.progress-row {
  display: flex;
  justify-content: space-between;
  font-size: 0.8rem;
  color: var(--muted);
  margin: 6px 0 4px;
}

.progress-track {
  width: 100%;
  height: 8px;
  border-radius: 999px;
  background: #0d131b;
  border: 1px solid var(--border);
  overflow: hidden;
}

.progress-fill {
  height: 100%;
  background: linear-gradient(90deg, #0284c7, #22c55e);
  border-radius: 999px;
}

progress {
  width: 100%;
  height: 10px;
  accent-color: var(--accent);
}

.list-clean {
  list-style: none;
  margin: 0;
  padding: 0;
  display: grid;
  gap: 8px;
}

.list-item {
  padding: 10px 12px;
  border-radius: 9px;
  background: var(--surface-2);
  border: 1px solid var(--border);
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  align-items: center;
  gap: 10px;
}

.mission-meta {
  display: grid;
  gap: 5px;
  font-size: 0.8rem;
  color: var(--muted);
  background: var(--surface-2);
  border: 1px solid var(--border);
  border-radius: 8px;
  padding: 10px;
  margin: 10px 0;
}

.table-wrap { overflow-x: auto; }

table {
  width: 100%;
  border-collapse: collapse;
  font-size: 0.85rem;
}

th, td {
  text-align: left;
  padding: 8px 10px;
  border-bottom: 1px solid var(--border);
}

th {
  font-size: 0.72rem;
  text-transform: uppercase;
  letter-spacing: 0.05em;
  color: var(--muted);
}

code {
  font-family: var(--mono);
  font-size: 0.82rem;
  background: #0d131b;
  border: 1px solid var(--border);
  padding: 2px 6px;
  border-radius: 6px;
  color: var(--accent);
}

@media (max-width: 920px) {
  .app-shell { flex-direction: column; }
  .sidebar {
    width: 100%;
    border-right: 0;
    border-bottom: 1px solid var(--border);
    padding: 14px;
  }
  .nav-group {
    flex-direction: row;
    flex-wrap: wrap;
  }
  .hero-card,
  .grid-2,
  .grid-3 { grid-template-columns: 1fr; }
  .workspace { padding: 16px; }
}

.copilot-grid {
  display: grid;
  grid-template-columns: 1.45fr 1fr;
  gap: 14px;
  margin-bottom: 16px;
}

@media (max-width: 1080px) {
  .copilot-grid { grid-template-columns: 1fr; }
}

.map-canvas {
  width: 100%;
  height: auto;
  display: block;
  border-radius: 10px;
  border: 1px solid var(--border);
  background: #0a121a;
}

.tel-grid {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 8px;
}

.tel-item {
  background: var(--surface-2);
  border: 1px solid var(--border);
  border-radius: 8px;
  padding: 8px 10px;
}

.tel-label {
  display: block;
  font-size: 0.68rem;
  text-transform: uppercase;
  letter-spacing: 0.05em;
  color: var(--muted);
}

.tel-val {
  display: block;
  margin-top: 2px;
  font-family: var(--mono);
  font-size: 0.95rem;
  font-weight: 700;
  color: var(--text);
}

.event-log {
  list-style: none;
  margin: 0;
  padding: 0;
  max-height: 150px;
  overflow-y: auto;
  display: grid;
  gap: 6px;
}

.event-log li {
  font-family: var(--mono);
  font-size: 0.76rem;
  padding: 6px 8px;
  border-radius: 7px;
  background: var(--surface-2);
  border: 1px solid var(--border);
  color: #cbd5e1;
}

.room-code-banner {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px;
}

.room-code-badge {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 6px 12px;
  border-radius: 9px;
  background: rgba(56, 189, 248, 0.16);
  border: 1px solid rgba(56, 189, 248, 0.55);
  color: #e0f2fe;
  font-size: 0.85rem;
}

.room-code-badge strong {
  font-family: var(--mono);
  font-size: 1.05rem;
  letter-spacing: 0.1em;
  color: #fbbf24;
}

.player-pill {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 5px 10px;
  border-radius: 999px;
  border: 1px solid var(--border-strong);
  background: var(--surface-2);
  color: var(--text);
  font: inherit;
  font-size: 0.8rem;
  font-weight: 600;
  cursor: pointer;
}

.player-pill.active {
  border-color: var(--accent);
  background: var(--accent-soft);
  color: #f8fafc;
}

.player-dot {
  width: 9px;
  height: 9px;
  border-radius: 50%;
  display: inline-block;
}

.slider-row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px;
}

.slider-control {
  display: flex;
  flex: 1 1 260px;
  flex-direction: row;
  align-items: center;
  gap: 8px;
  background: var(--surface-2);
  border: 1px solid var(--border);
  border-radius: 8px;
  padding: 5px 10px;
}

.slider-control input[type="range"] {
  flex: 1;
  padding: 0;
  border: 0;
  background: transparent;
  accent-color: var(--accent);
}

.slider-control input[type="number"] {
  width: 72px;
}

@media print {
  body { background: #fff; color: #111; }
  .sidebar, .notice-bar, .topbar-actions { display: none; }
  .card { border-color: #ccc; background: #fff; }
}
"""

_ICONS = {
    "brand": '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M12 2L19 7v10l-7 5-7-5V7l7-5z"/><circle cx="12" cy="12" r="3"/></svg>',
    "dashboard": '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="3" y="3" width="7" height="9" rx="1"/><rect x="14" y="3" width="7" height="5" rx="1"/><rect x="14" y="12" width="7" height="9" rx="1"/><rect x="3" y="16" width="7" height="5" rx="1"/></svg>',
    "courses": '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M4 19.5A2.5 2.5 0 0 1 6.5 17H20"/><path d="M6.5 2H20v20H6.5A2.5 2.5 0 0 1 4 19.5v-15A2.5 2.5 0 0 1 6.5 2z"/></svg>',
    "cohorts": '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M17 21v-2a4 4 0 0 0-4-4H5a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M23 21v-2a4 4 0 0 0-3-3.87"/><path d="M16 3.13a4 4 0 0 1 0 7.75"/></svg>',
    "students": '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M20 21v-2a4 4 0 0 0-4-4H8a4 4 0 0 0-4 4v2"/><circle cx="12" cy="7" r="4"/></svg>',
    "missions": '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><polygon points="3 11 22 2 13 21 11 13 3 11"/></svg>',
    "game": '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M6 9H4.5a2.5 2.5 0 0 1 0-5H6"/><path d="M18 9h1.5a2.5 2.5 0 0 0 0-5H18"/><path d="M4 22h16"/><path d="M10 14.66V17c0 .55-.47.98-.97 1.21C7.85 18.75 7 20.24 7 22"/><path d="M14 14.66V17c0 .55.47.98.97 1.21C16.15 18.75 17 20.24 17 22"/><path d="M18 2H6v7a6 6 0 0 0 12 0V2z"/></svg>',
    "assessments": '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M9 11l3 3L22 4"/><path d="M21 12v7a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h11"/></svg>',
    "reports": '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z"/><polyline points="14 2 14 8 20 8"/><line x1="16" y1="13" x2="8" y2="13"/><line x1="16" y1="17" x2="8" y2="17"/></svg>',
    "admin": '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 1 1-4 0v-.09a1.65 1.65 0 0 0-1-1.51 1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 1 1 0-4h.09a1.65 1.65 0 0 0 1.51-1 1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33h.09a1.65 1.65 0 0 0 1-1.51V3a2 2 0 1 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82v.09a1.65 1.65 0 0 0 1.51 1H21a2 2 0 1 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z"/></svg>',
    "radar": '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="4"/><path d="M12 12l5-5"/></svg>',
    "lab": '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="2" y="7" width="20" height="12" rx="2"/><circle cx="8" cy="13" r="2"/><circle cx="16" cy="13" r="2"/></svg>',
}

HERO_SVG = """
<svg viewBox="0 0 480 230" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Ilustração de drone sobre área de levantamento agrícola">
  <defs>
    <linearGradient id="sky" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="#0f2538"/>
      <stop offset="65%" stop-color="#173a52"/>
      <stop offset="100%" stop-color="#204f47"/>
    </linearGradient>
    <linearGradient id="field" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#1b4332"/>
      <stop offset="100%" stop-color="#2d6a4f"/>
    </linearGradient>
  </defs>
  <rect width="480" height="230" fill="url(#sky)"/>
  <circle cx="395" cy="48" r="24" fill="#38bdf8" opacity="0.16"/>
  <circle cx="395" cy="48" r="11" fill="#7dd3fc" opacity="0.35"/>
  <path d="M0 145 Q130 120 260 142 T480 132 L480 230 L0 230 Z" fill="url(#field)"/>
  <path d="M0 165 Q140 145 270 164 T480 154" fill="none" stroke="#52b788" stroke-width="1.5" opacity="0.5"/>
  <path d="M0 185 Q160 168 290 184 T480 176" fill="none" stroke="#74c69d" stroke-width="1.5" opacity="0.4"/>
  <path d="M0 205 Q170 190 310 206 T480 198" fill="none" stroke="#95d5b2" stroke-width="1.5" opacity="0.3"/>
  <polygon points="165,102 240,185 315,102" fill="#38bdf8" opacity="0.09"/>
  <line x1="175" y1="68" x2="305" y2="68" stroke="#94a3b8" stroke-width="4" stroke-linecap="round"/>
  <rect x="218" y="59" width="44" height="18" rx="6" fill="#e2e8f0"/>
  <rect x="230" y="75" width="20" height="12" rx="4" fill="#334155"/>
  <circle cx="240" cy="82" r="4" fill="#38bdf8"/>
  <ellipse cx="175" cy="61" rx="28" ry="4" fill="#7dd3fc" opacity="0.7"/>
  <ellipse cx="305" cy="61" rx="28" ry="4" fill="#7dd3fc" opacity="0.7"/>
  <circle cx="175" cy="68" r="4" fill="#22c55e"/>
  <circle cx="305" cy="68" r="4" fill="#ef4444"/>
  <text x="20" y="30" fill="#bae6fd" font-family="monospace" font-size="11">ALT 42m · GNSS 18 · GIMBAL -45°</text>
</svg>
"""


def icon(name):
    return _ICONS.get(name, "")


COPILOT_JS = """(function () {
  var canvas = document.getElementById("copilot-map");
  if (!canvas) return;
  var ctx = canvas.getContext("2d");
  var rangeMeters = 100;
  var roomCode = (canvas.getAttribute("data-room-code") || "").trim().toUpperCase();
  var selectedPlayerId = "ALL";
  var audioOn = false;
  var audioCtx = null;
  var lastState = { collisions: -1, photos: -1, nextCp: -1, warnAt: 0 };

  function syncTargetInputs(players) {
    var targetVal = selectedPlayerId || "ALL";
    var label = "TODOS";
    if (targetVal !== "ALL" && Array.isArray(players)) {
      var found = players.find(function (p) { return p.player_id === targetVal; });
      if (found) {
        label = found.player_name + (found.online ? "" : " (offline)");
      } else {
        targetVal = "ALL";
        selectedPlayerId = "ALL";
      }
    }
    document.querySelectorAll(".target-player-input").forEach(function (inp) {
      inp.value = targetVal;
    });
    var pill = document.getElementById("copilot-target-pill");
    if (pill) pill.textContent = "Controlando: " + label;
  }

  function bindRangePair(rangeId, numId) {
    var rEl = document.getElementById(rangeId);
    var nEl = document.getElementById(numId);
    if (!rEl || !nEl) return;
    rEl.addEventListener("input", function () { nEl.value = rEl.value; });
    nEl.addEventListener("input", function () { rEl.value = nEl.value; });
  }
  bindRangePair("cp-wind-range", "cp-wind-num");
  bindRangePair("cp-bat-range", "cp-bat-num");

  var copyBtn = document.getElementById("btn-copy-room-code");
  if (copyBtn) {
    copyBtn.addEventListener("click", function () {
      var codeEl = document.getElementById("active-room-code");
      var codeTxt = codeEl ? codeEl.textContent.trim() : roomCode;
      if (navigator.clipboard && codeTxt) {
        navigator.clipboard.writeText(codeTxt).then(function () {
          copyBtn.textContent = "Copiado!";
          setTimeout(function () { copyBtn.textContent = "Copiar código"; }, 1800);
        }).catch(function () {});
      }
    });
  }

  function ensureAudio() {
    if (!audioCtx && (window.AudioContext || window.webkitAudioContext)) {
      var Ctor = window.AudioContext || window.webkitAudioContext;
      audioCtx = new Ctor();
    }
    if (audioCtx && audioCtx.state === "suspended") {
      audioCtx.resume().catch(function () {});
    }
  }

  function beep(freq, dur, type, gainVal) {
    if (!audioOn) return;
    ensureAudio();
    if (!audioCtx) return;
    try {
      var osc = audioCtx.createOscillator();
      var g = audioCtx.createGain();
      osc.type = type || "sine";
      osc.frequency.value = freq;
      g.gain.setValueAtTime(gainVal || 0.08, audioCtx.currentTime);
      g.gain.exponentialRampToValueAtTime(0.0001, audioCtx.currentTime + dur);
      osc.connect(g);
      g.connect(audioCtx.destination);
      osc.start();
      osc.stop(audioCtx.currentTime + dur + 0.02);
    } catch (_e) {}
  }

  function playCue(kind) {
    if (kind === "radio") {
      beep(920, 0.07, "sine", 0.07);
      setTimeout(function () { beep(1240, 0.09, "sine", 0.07); }, 75);
    } else if (kind === "warn") {
      beep(480, 0.12, "square", 0.05);
      setTimeout(function () { beep(380, 0.14, "square", 0.05); }, 135);
    } else if (kind === "chime") {
      beep(784, 0.08, "triangle", 0.08);
      setTimeout(function () { beep(1046, 0.12, "triangle", 0.08); }, 85);
    }
  }

  var audioBtn = document.getElementById("copilot-audio-btn");
  if (audioBtn) {
    audioBtn.addEventListener("click", function () {
      audioOn = !audioOn;
      if (audioOn) {
        ensureAudio();
        playCue("radio");
      }
      audioBtn.textContent = audioOn ? "Som Co-Pilot: ON" : "Som Co-Pilot: OFF";
      audioBtn.className = audioOn ? "btn primary" : "btn";
    });
  }

  var rangeBtns = document.querySelectorAll("[data-map-range]");
  rangeBtns.forEach(function (btn) {
    btn.addEventListener("click", function () {
      var val = parseInt(btn.getAttribute("data-map-range") || "100", 10);
      if (val > 0) rangeMeters = val;
      rangeBtns.forEach(function (b) {
        b.className = b === btn ? "btn primary" : "btn";
      });
    });
  });

  document.querySelectorAll("form.copilot-ajax").forEach(function (form) {
    form.addEventListener("submit", function (ev) {
      ev.preventDefault();
      var body = new URLSearchParams(new FormData(form));
      fetch("/action", {
        method: "POST",
        headers: { "Content-Type": "application/x-www-form-urlencoded" },
        body: body.toString(),
      }).then(function (res) {
        if (res.ok) {
          playCue("radio");
          var input = form.querySelector('input[name="message"]');
          if (input) input.value = "";
          poll();
        } else {
          form.submit();
        }
      }).catch(function () {
        form.submit();
      });
    });
  });

  function setTel(key, val) {
    var el = document.querySelector('[data-tel="' + key + '"]');
    if (el) el.textContent = val;
  }

  function toPx(wx, wz, cx, cy, scale) {
    return [cx + wx * scale, cy + wz * scale];
  }

  function drawMap(snap) {
    var w = canvas.width;
    var h = canvas.height;
    var cx = w * 0.5;
    var cy = h * 0.62;
    var scale = Math.min(w, h) / rangeMeters;

    ctx.clearRect(0, 0, w, h);
    ctx.fillStyle = "#0a121a";
    ctx.fillRect(0, 0, w, h);

    // Metric grid every 10 m
    ctx.strokeStyle = "#162433";
    ctx.lineWidth = 1;
    for (var m = -120; m <= 120; m += 10) {
      var gx = cx + m * scale;
      var gy = cy + m * scale;
      if (gx >= 0 && gx <= w) {
        ctx.beginPath(); ctx.moveTo(gx, 0); ctx.lineTo(gx, h); ctx.stroke();
      }
      if (gy >= 0 && gy <= h) {
        ctx.beginPath(); ctx.moveTo(0, gy); ctx.lineTo(w, gy); ctx.stroke();
      }
    }

    var world = snap.world || {};
    var fenceX = typeof world.fence_x === "number" ? world.fence_x : -18;
    var fenceZ = world.fence_z || [-12, -88];
    var f0 = toPx(fenceX, fenceZ[0], cx, cy, scale);
    var f1 = toPx(fenceX, fenceZ[1], cx, cy, scale);
    ctx.strokeStyle = "#94785a";
    ctx.lineWidth = 2;
    ctx.beginPath(); ctx.moveTo(f0[0], f0[1]); ctx.lineTo(f1[0], f1[1]); ctx.stroke();

    var cabX = typeof world.cables_x === "number" ? world.cables_x : 14;
    var cabZ = world.cables_z || [-18, -66];
    var c0 = toPx(cabX, cabZ[0], cx, cy, scale);
    var c1 = toPx(cabX, cabZ[1], cx, cy, scale);
    ctx.strokeStyle = "#f59e0b";
    ctx.lineWidth = 2;
    ctx.setLineDash([4, 4]);
    ctx.beginPath(); ctx.moveTo(c0[0], c0[1]); ctx.lineTo(c1[0], c1[1]); ctx.stroke();
    ctx.setLineDash([]);
    ctx.fillStyle = "#f59e0b";
    ctx.font = "11px monospace";
    ctx.fillText("Cabos 8.5m", c0[0] + 6, (c0[1] + c1[1]) * 0.5);

    var tw = world.tower || [16, -28];
    var twP = toPx(tw[0], tw[1], cx, cy, scale);
    ctx.fillStyle = "#ef4444";
    ctx.beginPath(); ctx.arc(twP[0], twP[1], 6, 0, Math.PI * 2); ctx.fill();
    ctx.fillStyle = "#fca5a5";
    ctx.fillText("Torre 14m", twP[0] + 8, twP[1] + 4);

    // Home Pad
    var hp = world.home_pad || [0, 0];
    var hpP = toPx(hp[0], hp[1], cx, cy, scale);
    ctx.strokeStyle = "#eab308";
    ctx.lineWidth = 2;
    ctx.beginPath(); ctx.arc(hpP[0], hpP[1], 8, 0, Math.PI * 2); ctx.stroke();
    ctx.fillStyle = "#fde047";
    ctx.font = "bold 11px monospace";
    ctx.fillText("H", hpP[0] - 4, hpP[1] + 4);

    var latest = snap.latest || {};
    var g = latest.game || {};
    if (g.active && Array.isArray(world.checkpoints)) {
      world.checkpoints.forEach(function (cp, idx) {
        var cpP = toPx(cp[0], cp[1], cx, cy, scale);
        var done = idx < (g.next_cp || 0);
        var curr = idx === (g.next_cp || 0) && !g.finished;
        ctx.strokeStyle = done ? "#22c55e" : (curr ? "#fbbf24" : "#38bdf8");
        ctx.lineWidth = curr ? 3 : 2;
        ctx.beginPath(); ctx.arc(cpP[0], cpP[1], 9, 0, Math.PI * 2); ctx.stroke();
        ctx.fillStyle = ctx.strokeStyle;
        ctx.fillText(String(idx + 1), cpP[0] - 3, cpP[1] + 4);
      });
    }

    // Dynamic Home marker if moved
    if (typeof latest.home_x === "number" && (Math.abs(latest.home_x) > 0.2 || Math.abs(latest.home_z || 0) > 0.2)) {
      var dh = toPx(latest.home_x, latest.home_z || 0, cx, cy, scale);
      ctx.strokeStyle = "#38bdf8";
      ctx.beginPath(); ctx.arc(dh[0], dh[1], 6, 0, Math.PI * 2); ctx.stroke();
    }

    // Flight trails & drones (separate trail & color per player)
    var players = Array.isArray(snap.players) && snap.players.length ? snap.players : null;
    if (players) {
      var legendItems = [];
      players.forEach(function (pl) {
        var col = pl.color || "#38bdf8";
        var isSel = selectedPlayerId === pl.player_id;
        var pTrail = pl.trail || [];
        if (pTrail.length > 1) {
          ctx.strokeStyle = col;
          ctx.lineWidth = isSel ? 3.2 : 2.0;
          ctx.beginPath();
          for (var i = 0; i < pTrail.length; i++) {
            var pt = toPx(pTrail[i][0], pTrail[i][1], cx, cy, scale);
            if (i === 0) ctx.moveTo(pt[0], pt[1]);
            else ctx.lineTo(pt[0], pt[1]);
          }
          ctx.stroke();
        }
        var pLat = pl.latest || {};
        if (typeof pLat.pos_x === "number") {
          var dp = toPx(pLat.pos_x, pLat.pos_z || 0, cx, cy, scale);
          var rad = ((pLat.heading_deg || 0) * Math.PI) / 180.0;
          ctx.save();
          ctx.translate(dp[0], dp[1]);
          ctx.rotate(rad);
          ctx.fillStyle = col;
          ctx.strokeStyle = isSel ? "#ffffff" : "#0a121a";
          ctx.lineWidth = isSel ? 2 : 1.2;
          ctx.beginPath();
          ctx.moveTo(0, -11);
          ctx.lineTo(8, 8);
          ctx.lineTo(0, 4);
          ctx.lineTo(-8, 8);
          ctx.closePath();
          ctx.fill();
          ctx.stroke();
          ctx.restore();
          ctx.fillStyle = col;
          ctx.font = "bold 11px monospace";
          ctx.fillText(pl.player_name || pl.player_id, dp[0] + 10, dp[1] - 6);
        }
        legendItems.push((pl.player_name || pl.player_id) + " (" + pTrail.length + ")");
      });
      ctx.fillStyle = "#8ea0b5";
      ctx.font = "11px monospace";
      var prefix = roomCode ? ("Sala " + roomCode + " · ") : "";
      ctx.fillText(prefix + "N (-Z) ↑ · Escala: " + rangeMeters + "m · " + legendItems.join(" | "), 12, 20);
    } else {
      var trail = snap.trail || [];
      if (trail.length > 1) {
        ctx.strokeStyle = "#38bdf8";
        ctx.lineWidth = 2.2;
        ctx.beginPath();
        for (var i = 0; i < trail.length; i++) {
          var pt = toPx(trail[i][0], trail[i][1], cx, cy, scale);
          if (i === 0) ctx.moveTo(pt[0], pt[1]);
          else ctx.lineTo(pt[0], pt[1]);
        }
        ctx.stroke();
      }
      if (typeof latest.pos_x === "number") {
        var dp = toPx(latest.pos_x, latest.pos_z || 0, cx, cy, scale);
        var rad = ((latest.heading_deg || 0) * Math.PI) / 180.0;
        ctx.save();
        ctx.translate(dp[0], dp[1]);
        ctx.rotate(rad);
        ctx.fillStyle = latest.armed ? "#22c55e" : "#38bdf8";
        ctx.beginPath();
        ctx.moveTo(0, -11);
        ctx.lineTo(8, 8);
        ctx.lineTo(0, 4);
        ctx.lineTo(-8, 8);
        ctx.closePath();
        ctx.fill();
        ctx.restore();
      }
      ctx.fillStyle = "#8ea0b5";
      ctx.font = "11px monospace";
      ctx.fillText("N (-Z) ↑   Escala: " + rangeMeters + "m   Pontos no rastro: " + trail.length, 12, 20);
    }
  }

  function renderPlayerBar(players) {
    var bar = document.getElementById("copilot-player-bar");
    if (!bar) return;
    while (bar.firstChild) bar.removeChild(bar.firstChild);
    var allBtn = document.createElement("button");
    allBtn.type = "button";
    allBtn.className = "player-pill" + (selectedPlayerId === "ALL" ? " active" : "");
    allBtn.textContent = "TODOS (" + players.length + ")";
    allBtn.addEventListener("click", function () {
      selectedPlayerId = "ALL";
      syncTargetInputs(players);
      poll();
    });
    bar.appendChild(allBtn);

    players.forEach(function (pl) {
      var btn = document.createElement("button");
      btn.type = "button";
      btn.className = "player-pill" + (selectedPlayerId === pl.player_id ? " active" : "");
      var dot = document.createElement("span");
      dot.className = "player-dot";
      dot.style.background = pl.color || "#38bdf8";
      btn.appendChild(dot);
      var lbl = document.createTextNode(" " + (pl.player_name || pl.player_id) + (pl.online ? "" : " (off)"));
      btn.appendChild(lbl);
      btn.addEventListener("click", function () {
        selectedPlayerId = pl.player_id;
        syncTargetInputs(players);
        poll();
      });
      bar.appendChild(btn);
    });
  }

  function updateDom(snap) {
    var statusEl = document.getElementById("copilot-status");
    var players = Array.isArray(snap.players) ? snap.players : [];
    renderPlayerBar(players);
    syncTargetInputs(players);

    var activePlayer = null;
    if (selectedPlayerId !== "ALL") {
      activePlayer = players.find(function (p) { return p.player_id === selectedPlayerId; }) || null;
    }
    var latest = activePlayer ? (activePlayer.latest || {}) : (snap.latest || {});
    var online = activePlayer ? !!activePlayer.online : !!snap.online;
    var ageVal = activePlayer ? activePlayer.age_ms : snap.age_ms;
    if (statusEl) {
      statusEl.textContent = online
        ? (roomCode ? ("SALA " + roomCode + " · CONECTADO (" + (ageVal || 0) + " ms)") : ("FLIGHT LAB CONECTADO (" + (ageVal || 0) + " ms)"))
        : (roomCode ? ("SALA " + roomCode + " · AGUARDANDO PILOTOS") : "AGUARDANDO FLIGHT LAB (abra sis-simulator)");
      statusEl.className = online ? "pill ok" : "pill warn";
    }

    var fs = snap.flight_state || {};
    setTel("scenario", latest.scenario || fs.scenario || "LIVRE");
    setTel("mode", latest.mode || "—");
    setTel("alt", typeof latest.alt_m === "number" ? latest.alt_m.toFixed(1) + " m" : "—");
    setTel("speed", typeof latest.speed_ms === "number" ? latest.speed_ms.toFixed(1) + " m/s" : "—");
    setTel("dist", typeof latest.dist_home_m === "number" ? latest.dist_home_m.toFixed(1) + " m" : "—");
    setTel("heading", typeof latest.heading_deg === "number" ? Math.round(latest.heading_deg) + "°" : "—");
    setTel("battery", typeof latest.battery_pct === "number" ? latest.battery_pct.toFixed(0) + "% (" + (latest.voltage || 0).toFixed(1) + "V)" : "—");
    setTel("gnss", latest.gnss_enabled === false ? "ATTI (0 sat)" : ("GNSS " + (latest.satellites != null ? latest.satellites : "18")));
    setTel("signal", typeof latest.signal_pct === "number" ? latest.signal_pct.toFixed(0) + "%" : "—");
    setTel("wind", typeof latest.wind_speed_ms === "number" ? latest.wind_speed_ms.toFixed(1) + " m/s" : "—");
    setTel("gimbal", typeof latest.gimbal_deg === "number" ? latest.gimbal_deg.toFixed(0) + "° / " + (latest.zoom_factor || 1).toFixed(1) + "x" : "—");
    setTel("media", (latest.photo_count || 0) + " foto(s) / " + (latest.clips_count || 0) + " clip(s)");
    setTel("collisions", String(latest.collisions || 0));

    var g = latest.game || {};
    var gameBox = document.getElementById("copilot-game-line");
    if (gameBox) {
      gameBox.textContent = g.active
        ? (g.finished ? ("GAME FINALIZADO: " + (g.medal || "CONCLUÍDO") + " (" + g.score + " pts)") : ("GAME ATIVO: Score " + g.score + " · CP " + g.next_cp + "/" + g.total_cp + " · " + g.time_left_s + "s"))
        : "Modo Game inativo no Flight Lab";
    }

    var warnList = [];
    if (latest.critical_autoland) warnList.push("Bateria crítica <= 10%");
    if (typeof latest.signal_pct === "number" && latest.signal_pct <= 0.5) warnList.push("Sinal O4 perdido");
    if (latest.gnss_enabled === false) warnList.push("Modo ATTI (sem GNSS)");
    if (latest.apas_braking) warnList.push("APAS freando");
    if (latest.high_wind_warning) warnList.push("Vento forte >= 10 m/s");
    if (latest.rth_active) warnList.push("RTH ativo (" + (latest.rth_phase || "") + ")");
    var warnEl = document.getElementById("copilot-warnings");
    if (warnEl) {
      warnEl.textContent = warnList.length ? ("Alertas: " + warnList.join(" · ")) : "Sem alertas críticos ativos.";
    }

    // Audio notifications on state transitions
    if (lastState.collisions >= 0 && (latest.collisions || 0) > lastState.collisions) {
      playCue("warn");
    } else if (lastState.photos >= 0 && (latest.photo_count || 0) > lastState.photos) {
      playCue("chime");
    } else if (g.active && lastState.nextCp >= 0 && (g.next_cp || 0) > lastState.nextCp) {
      playCue("chime");
    }
    var nowMs = Date.now();
    if (online && (latest.critical_autoland || (typeof latest.signal_pct === "number" && latest.signal_pct <= 0.5)) && nowMs - lastState.warnAt > 3000) {
      playCue("warn");
      lastState.warnAt = nowMs;
    }
    lastState.collisions = latest.collisions || 0;
    lastState.photos = latest.photo_count || 0;
    lastState.nextCp = g.next_cp || 0;

    var logEl = document.getElementById("copilot-events");
    if (logEl) {
      while (logEl.firstChild) logEl.removeChild(logEl.firstChild);
      var evs = snap.events || [];
      if (!evs.length) {
        var emptyLi = document.createElement("li");
        emptyLi.textContent = "Aguardando eventos do simulador...";
        logEl.appendChild(emptyLi);
      } else {
        evs.forEach(function (item) {
          var li = document.createElement("li");
          li.textContent = item;
          logEl.appendChild(li);
        });
      }
    }
  }

  function poll() {
    var url = roomCode ? ("/api/telemetry?room=" + encodeURIComponent(roomCode)) : "/api/telemetry";
    fetch(url, { cache: "no-store" })
      .then(function (r) { return r.json(); })
      .then(function (snap) {
        drawMap(snap);
        updateDom(snap);
      })
      .catch(function () {});
  }

  poll();
  setInterval(poll, 250);
})();
"""
