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
