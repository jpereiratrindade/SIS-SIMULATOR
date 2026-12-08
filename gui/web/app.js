(() => {
  const CHANNEL_ORDER = [
    ["roll", "Roll"],
    ["pitch", "Pitch"],
    ["throttle", "Throttle"],
    ["yaw", "Yaw"],
    ["left_dial", "Dial Esquerdo"],
    ["right_dial", "Dial Direito"],
  ];

  const MAX_TRAIL = 18;
  const trails = { left: [], right: [] };
  let latestState = null;

  const el = {
    brandDot: document.getElementById("brand-dot"),
    statusDetail: document.getElementById("status-detail"),
    pillStatus: document.getElementById("pill-status"),
    pillHz: document.getElementById("pill-hz"),
    pillThrottle: document.getElementById("pill-throttle"),
    pillFailsafe: document.getElementById("pill-failsafe"),
    deviceNodes: document.getElementById("device-nodes"),
    sseState: document.getElementById("sse-state"),
    calibrationTag: document.getElementById("calibration-tag"),
    telemetryBody: document.getElementById("telemetry-body"),
    statPackets: document.getElementById("stat-packets"),
    statUptime: document.getElementById("stat-uptime"),
    statTarget: document.getElementById("stat-target"),
    leftCanvas: document.getElementById("gimbal-left"),
    rightCanvas: document.getElementById("gimbal-right"),
  };

  function pctText(norm) {
    const p = Math.round(norm * 100);
    return `${p > 0 ? "+" : ""}${p}%`;
  }

  function rawText(raw) {
    return raw === null || raw === undefined ? "---" : String(raw);
  }

  function pushTrail(name, x, y) {
    const list = trails[name];
    const last = list[list.length - 1];
    if (!last || Math.hypot(last.x - x, last.y - y) > 0.008) {
      list.push({ x, y });
      if (list.length > MAX_TRAIL) list.shift();
    }
  }

  function updateStatusUI(state) {
    const statusMap = {
      connected: ["RC 2 Conectado", "ok"],
      waiting: ["Aguardando RC 2", "warn"],
      retrying: ["Tentando USB…", "warn"],
      link_lost: ["Link perdido", "err"],
    };
    const [label, cls] = statusMap[state.status] || [state.status, "warn"];

    el.brandDot.className = `brand-dot ${cls}`;
    el.pillStatus.className = `pill pill-status ${cls}`;
    el.pillStatus.textContent = label;
    el.statusDetail.textContent = state.detail || "";

    el.pillHz.textContent = `${Number(state.rate_hz || 0).toFixed(1)} Hz`;
    el.pillThrottle.textContent = `Throttle: ${state.throttle_half ? "Half (0 no centro)" : "Full"}`;
    el.pillFailsafe.classList.toggle("hidden", !state.failsafe);

    const nodes = state.device_nodes || [];
    el.deviceNodes.innerHTML = "";
    if (nodes.length === 0) {
      const span = document.createElement("span");
      span.className = "pill pill-node";
      span.textContent = "(sem nó legível)";
      el.deviceNodes.appendChild(span);
    } else {
      for (const n of nodes) {
        const span = document.createElement("span");
        span.className = "pill pill-node";
        span.textContent = n;
        el.deviceNodes.appendChild(span);
      }
    }

    el.calibrationTag.textContent = state.has_calibration
      ? `Calibração: ${state.config_path}`
      : "Calibração: padrão (364 / 1024 / 1684)";
    el.statPackets.textContent = `Pacotes: ${state.packets}`;
    el.statUptime.textContent = `Uptime: ${Number(state.uptime_s || 0).toFixed(1)} s`;
    el.statTarget.textContent = `Taxa alvo: ${state.target_rate} Hz`;
  }

  function updateStickReadout(ch, data) {
    const pctEl = document.getElementById(`val-${ch}-pct`);
    const subEl = document.getElementById(`val-${ch}-sub`);
    if (!pctEl || !subEl || !data) return;
    pctEl.textContent = pctText(data.norm);
    subEl.textContent = `raw ${rawText(data.raw)} · out ${data.out}`;
  }

  function updateDial(ch, data) {
    const numEl = document.getElementById(`val-${ch}-num`);
    const barEl = document.getElementById(`bar-${ch}`);
    const thumbEl = document.getElementById(`thumb-${ch}`);
    if (!numEl || !barEl || !thumbEl || !data) return;

    const norm = Math.max(-1, Math.min(1, data.norm));
    numEl.textContent = `${pctText(norm)} · raw ${rawText(data.raw)} · out ${data.out}`;

    const halfPct = Math.abs(norm) * 50;
    if (norm >= 0) {
      barEl.style.left = "50%";
      barEl.style.width = `${halfPct}%`;
    } else {
      barEl.style.left = `${50 - halfPct}%`;
      barEl.style.width = `${halfPct}%`;
    }
    thumbEl.style.left = `${50 + norm * 50}%`;
  }

  function updateButtons(buttons) {
    for (const btn of buttons || []) {
      const tile = document.querySelector(`.btn-tile[data-btn="${btn.index}"]`);
      if (tile) tile.classList.toggle("active", Boolean(btn.pressed));
    }
  }

  function updateTable(channels) {
    const rows = [];
    for (const [key, label] of CHANNEL_ORDER) {
      const c = channels[key];
      if (!c) continue;
      rows.push(
        `<tr>` +
          `<td>${label}</td>` +
          `<td>${c.axis}</td>` +
          `<td>${rawText(c.raw)}</td>` +
          `<td>${c.norm >= 0 ? "+" : ""}${Number(c.norm).toFixed(3)}</td>` +
          `<td>${c.out}</td>` +
          `<td>${c.min} / ${c.center} / ${c.max}</td>` +
        `</tr>`
      );
    }
    el.telemetryBody.innerHTML = rows.join("");
  }

  function applyState(state) {
    latestState = state;
    updateStatusUI(state);
    const ch = state.channels || {};
    updateStickReadout("throttle", ch.throttle);
    updateStickReadout("yaw", ch.yaw);
    updateStickReadout("pitch", ch.pitch);
    updateStickReadout("roll", ch.roll);
    updateDial("left_dial", ch.left_dial);
    updateDial("right_dial", ch.right_dial);
    updateButtons(state.buttons);
    updateTable(ch);

    if (ch.yaw && ch.throttle) {
      pushTrail("left", ch.yaw.norm, ch.throttle.norm);
    }
    if (ch.roll && ch.pitch) {
      pushTrail("right", ch.roll.norm, ch.pitch.norm);
    }
  }

  function drawGimbal(canvas, xNorm, yNorm, trail, opts) {
    const rect = canvas.getBoundingClientRect();
    const size = Math.max(120, Math.floor(rect.width));
    const dpr = window.devicePixelRatio || 1;
    const targetPx = Math.round(size * dpr);
    if (canvas.width !== targetPx || canvas.height !== targetPx) {
      canvas.width = targetPx;
      canvas.height = targetPx;
    }

    const ctx = canvas.getContext("2d");
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, size, size);

    const pad = 22;
    const span = size - pad * 2;
    const cx = size / 2;
    const cy = size / 2;
    const half = span / 2;

    const toPx = (nx, ny) => ({
      x: cx + Math.max(-1, Math.min(1, nx)) * half,
      y: cy - Math.max(-1, Math.min(1, ny)) * half,
    });

    // Subtle grid
    ctx.strokeStyle = "#1b2636";
    ctx.lineWidth = 1;
    for (const f of [-0.5, 0.5]) {
      const gx = cx + f * half;
      const gy = cy + f * half;
      ctx.beginPath();
      ctx.moveTo(gx, pad);
      ctx.lineTo(gx, size - pad);
      ctx.stroke();

      ctx.beginPath();
      ctx.moveTo(pad, gy);
      ctx.lineTo(size - pad, gy);
      ctx.stroke();
    }

    // Outer travel box & circular guide
    ctx.strokeStyle = "#29384d";
    ctx.lineWidth = 1.5;
    ctx.strokeRect(pad, pad, span, span);

    ctx.beginPath();
    ctx.arc(cx, cy, half, 0, Math.PI * 2);
    ctx.strokeStyle = "rgba(56, 189, 248, 0.16)";
    ctx.stroke();

    // Crosshair
    ctx.strokeStyle = "#33465f";
    ctx.lineWidth = 1;
    ctx.beginPath();
    ctx.moveTo(cx, pad);
    ctx.lineTo(cx, size - pad);
    ctx.moveTo(pad, cy);
    ctx.lineTo(size - pad, cy);
    ctx.stroke();

    if (opts.halfThrottleHint) {
      ctx.save();
      ctx.setLineDash([4, 4]);
      ctx.strokeStyle = "rgba(245, 158, 11, 0.45)";
      ctx.beginPath();
      ctx.moveTo(pad, size - pad);
      ctx.lineTo(size - pad, size - pad);
      ctx.stroke();
      ctx.restore();
    }

    // Trail
    if (trail.length > 1) {
      for (let i = 1; i < trail.length; i++) {
        const a = toPx(trail[i - 1].x, trail[i - 1].y);
        const b = toPx(trail[i].x, trail[i].y);
        const alpha = (i / trail.length) * 0.45;
        ctx.strokeStyle = `rgba(56, 189, 248, ${alpha.toFixed(3)})`;
        ctx.lineWidth = 2;
        ctx.beginPath();
        ctx.moveTo(a.x, a.y);
        ctx.lineTo(b.x, b.y);
        ctx.stroke();
      }
    }

    // Center-to-stick vector & puck
    const pt = toPx(xNorm, yNorm);
    const activeColor = opts.failsafe ? "#f59e0b" : "#38bdf8";

    ctx.strokeStyle = opts.failsafe ? "rgba(245, 158, 11, 0.55)" : "rgba(56, 189, 248, 0.6)";
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.moveTo(cx, cy);
    ctx.lineTo(pt.x, pt.y);
    ctx.stroke();

    ctx.beginPath();
    ctx.arc(pt.x, pt.y, 12, 0, Math.PI * 2);
    ctx.fillStyle = opts.failsafe ? "rgba(245, 158, 11, 0.2)" : "rgba(56, 189, 248, 0.22)";
    ctx.fill();

    ctx.beginPath();
    ctx.arc(pt.x, pt.y, 6.5, 0, Math.PI * 2);
    ctx.fillStyle = activeColor;
    ctx.fill();
    ctx.lineWidth = 2;
    ctx.strokeStyle = "#f8fafc";
    ctx.stroke();
  }

  function renderLoop() {
    const ch = latestState?.channels || {};
    const failsafe = Boolean(latestState?.failsafe ?? true);
    const halfThr = Boolean(latestState?.throttle_half);

    drawGimbal(
      el.leftCanvas,
      ch.yaw?.norm ?? 0,
      ch.throttle?.norm ?? -1,
      trails.left,
      { failsafe, halfThrottleHint: halfThr }
    );
    drawGimbal(
      el.rightCanvas,
      ch.roll?.norm ?? 0,
      ch.pitch?.norm ?? 0,
      trails.right,
      { failsafe, halfThrottleHint: false }
    );
    requestAnimationFrame(renderLoop);
  }

  function connectSSE() {
    const es = new EventSource("/events");
    es.onopen = () => {
      el.sseState.textContent = "SSE: ao vivo";
    };
    es.onmessage = (ev) => {
      try {
        applyState(JSON.parse(ev.data));
      } catch (err) {
        console.error("Erro ao ler snapshot SSE:", err);
      }
    };
    es.onerror = () => {
      el.sseState.textContent = "SSE: reconectando…";
    };
  }

  fetch("/api/state")
    .then((r) => (r.ok ? r.json() : null))
    .then((data) => {
      if (data) applyState(data);
    })
    .catch(() => {});

  connectSSE();
  requestAnimationFrame(renderLoop);
})();
