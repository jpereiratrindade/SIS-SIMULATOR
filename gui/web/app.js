(() => {
  const CHANNEL_ORDER = [
    ["roll", "Roll"],
    ["pitch", "Pitch"],
    ["throttle", "Throttle"],
    ["yaw", "Yaw"],
    ["left_dial", "Dial Esquerdo"],
    ["right_dial", "Dial Direito"],
  ];

  const ACTION_OPTIONS = [
    ["none", "Nenhuma"],
    ["gimbal_recenter_90", "Gimbal 0° / -90°"],
    ["cycle_camera", "Alternar Câmera"],
    ["toggle_hud", "Alternar Diagnóstico HUD"],
    ["flight_pause", "Flight Pause"],
    ["toggle_rth", "Ativar / Cancelar RTH"],
    ["set_home", "Atualizar Ponto Home"],
    ["take_photo", "Tirar Foto (Shutter)"],
    ["toggle_record", "Gravar Vídeo (REC)"],
    ["toggle_photo_interval", "Alternar Intervalo Foto"],
    ["toggle_camera_mode", "Alternar Modo Foto/Vídeo"],
    ["cycle_mode", "Alternar Modo (C/N/S)"],
    ["zoom_reset", "Resetar Zoom (1.0x)"],
    ["create_room", "Criar Sala Multiplayer"],
  ];

  const STICK_MODE_META = {
    mode1: {
      badge: "Modo 1",
      leftTitle: "Stick Esquerdo (Modo 1)",
      leftAxes: "Pitch (ABS_Y) · Yaw (ABS_RX)",
      leftY: ["pitch", "PITCH"],
      leftX: ["yaw", "YAW"],
      rightTitle: "Stick Direito (Modo 1)",
      rightAxes: "Throttle (ABS_Z) · Roll (ABS_X)",
      rightY: ["throttle", "THR"],
      rightX: ["roll", "ROLL"],
    },
    mode2: {
      badge: "Modo 2",
      leftTitle: "Stick Esquerdo",
      leftAxes: "Throttle (ABS_Z) · Yaw (ABS_RX)",
      leftY: ["throttle", "THR"],
      leftX: ["yaw", "YAW"],
      rightTitle: "Stick Direito",
      rightAxes: "Pitch (ABS_Y) · Roll (ABS_X)",
      rightY: ["pitch", "PITCH"],
      rightX: ["roll", "ROLL"],
    },
    mode3: {
      badge: "Modo 3",
      leftTitle: "Stick Esquerdo (Modo 3)",
      leftAxes: "Pitch (ABS_Y) · Roll (ABS_X)",
      leftY: ["pitch", "PITCH"],
      leftX: ["roll", "ROLL"],
      rightTitle: "Stick Direito (Modo 3)",
      rightAxes: "Throttle (ABS_Z) · Yaw (ABS_RX)",
      rightY: ["throttle", "THR"],
      rightX: ["yaw", "YAW"],
    },
  };

  const MAX_TRAIL = 18;
  const trails = { left: [], right: [] };
  let latestState = null;
  let calBuilt = false;

  const el = {
    brandDot: document.getElementById("brand-dot"),
    statusDetail: document.getElementById("status-detail"),
    pillStatus: document.getElementById("pill-status"),
    pillHz: document.getElementById("pill-hz"),
    pillThrottle: document.getElementById("pill-throttle"),
    pillStickMode: document.getElementById("pill-stick-mode"),
    pillCsc: document.getElementById("pill-csc"),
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
    leftTitle: document.getElementById("left-stick-title"),
    leftAxes: document.getElementById("left-stick-axes"),
    rightTitle: document.getElementById("right-stick-title"),
    rightAxes: document.getElementById("right-stick-axes"),
    leftYName: document.getElementById("left-y-name"),
    leftXName: document.getElementById("left-x-name"),
    rightYName: document.getElementById("right-y-name"),
    rightXName: document.getElementById("right-x-name"),
    rc2Feedback: document.getElementById("rc2-action-feedback"),
    calSaveStatus: document.getElementById("cal-save-status"),
    inputRthAlt: document.getElementById("input-rth-alt"),
    btnPause: document.getElementById("btn-flight-pause"),
    btnRth: document.getElementById("btn-rth"),
    btnSetHome: document.getElementById("btn-set-home"),
    btnCamMode: document.getElementById("btn-cam-mode"),
    selectPhotoInterval: document.getElementById("select-photo-interval"),
    btnFocus: document.getElementById("btn-focus"),
    btnShutter: document.getElementById("btn-shutter"),
    photoCount: document.getElementById("photo-count"),
    btnRecord: document.getElementById("btn-record"),
    recordLabel: document.getElementById("record-label"),
    opsScenarioTag: document.getElementById("ops-scenario-tag"),
    rangeWindSpeed: document.getElementById("range-wind-speed"),
    inputWindSpeed: document.getElementById("input-wind-speed"),
    btnApplyWindSpeed: document.getElementById("btn-apply-wind-speed"),
    inputWindDir: document.getElementById("input-wind-dir"),
    rangeBatteryPct: document.getElementById("range-battery-pct"),
    inputBatteryPct: document.getElementById("input-battery-pct"),
    btnApplyBattery: document.getElementById("btn-apply-battery"),
    btnToggleGnss: document.getElementById("btn-toggle-gnss"),
    btnToggleApas: document.getElementById("btn-toggle-apas"),
    selectFailsafeAction: document.getElementById("select-failsafe-action"),
    selectC1: document.getElementById("select-c1-action"),
    selectC2: document.getElementById("select-c2-action"),
    calGrid: document.getElementById("cal-grid"),
    hwModelTag: document.getElementById("hw-model-tag"),
    hwModelName: document.getElementById("hw-model-name"),
    hwMapStatus: document.getElementById("hw-map-status"),
    hwOtherTotal: document.getElementById("hw-other-total"),
    hwCmds: document.getElementById("hw-cmds"),
  };

  function pctText(norm) {
    const p = Math.round(norm * 100);
    return `${p > 0 ? "+" : ""}${p}%`;
  }

  function rawText(raw) {
    return raw === null || raw === undefined ? "---" : String(raw);
  }

  function formatTimer(seconds) {
    const total = Math.max(0, Math.floor(seconds || 0));
    const mm = String(Math.floor(total / 60)).padStart(2, "0");
    const ss = String(total % 60).padStart(2, "0");
    return `${mm}:${ss}`;
  }

  function pushTrail(name, x, y) {
    const list = trails[name];
    const last = list[list.length - 1];
    if (!last || Math.hypot(last.x - x, last.y - y) > 0.008) {
      list.push({ x, y });
      if (list.length > MAX_TRAIL) list.shift();
    }
  }

  async function postJson(url, payload, statusEl) {
    try {
      const resp = await fetch(url, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(payload),
      });
      const data = await resp.json().catch(() => ({}));
      if (!resp.ok || data.ok === false) {
        if (statusEl) statusEl.textContent = `Erro: ${data.error || resp.status}`;
        return null;
      }
      if (statusEl) statusEl.textContent = "Aplicado";
      return data;
    } catch (err) {
      if (statusEl) statusEl.textContent = "Falha de comunicação";
      return null;
    }
  }

  function populateActionSelect(selectEl) {
    if (!selectEl) return;
    selectEl.innerHTML = "";
    for (const [val, label] of ACTION_OPTIONS) {
      const opt = document.createElement("option");
      opt.value = val;
      opt.textContent = label;
      selectEl.appendChild(opt);
    }
  }

  function syncSelect(selectEl, value) {
    if (!selectEl || document.activeElement === selectEl || value === undefined) return;
    if (selectEl.value !== value) selectEl.value = value;
  }

  function buildCalibrationRows(calibration) {
    if (!el.calGrid || !calibration) return;
    el.calGrid.innerHTML = "";
    for (const [ch, label] of CHANNEL_ORDER) {
      const c = calibration[ch];
      if (!c) continue;
      const row = document.createElement("div");
      row.className = "cal-row";
      row.innerHTML = `
        <span class="cal-row-label">${label}</span>
        <label class="inline-field">
          <span>DZ</span>
          <input type="number" id="cal-dz-${ch}" min="0" max="0.45" step="0.01" value="${Number(c.deadzone).toFixed(2)}">
        </label>
        <label class="cal-inv">
          <input type="checkbox" id="cal-inv-${ch}" ${c.invert ? "checked" : ""}>
          <span>Inv</span>
        </label>
      `;
      el.calGrid.appendChild(row);
    }
    calBuilt = true;
  }

  function syncCalibrationRows(calibration) {
    if (!calibration) return;
    if (!calBuilt) {
      buildCalibrationRows(calibration);
      return;
    }
    for (const [ch] of CHANNEL_ORDER) {
      const c = calibration[ch];
      if (!c) continue;
      const dzInput = document.getElementById(`cal-dz-${ch}`);
      const invInput = document.getElementById(`cal-inv-${ch}`);
      if (dzInput && document.activeElement !== dzInput) {
        const nextVal = Number(c.deadzone).toFixed(2);
        if (dzInput.value !== nextVal) dzInput.value = nextVal;
      }
      if (invInput && document.activeElement !== invInput) {
        invInput.checked = Boolean(c.invert);
      }
    }
  }

  function collectCalibrationPayload(save) {
    const channels = {};
    for (const [ch] of CHANNEL_ORDER) {
      const dzInput = document.getElementById(`cal-dz-${ch}`);
      const invInput = document.getElementById(`cal-inv-${ch}`);
      if (!dzInput || !invInput) continue;
      const dz = Math.max(0, Math.min(0.45, parseFloat(dzInput.value) || 0));
      channels[ch] = {
        deadzone: Number(dz.toFixed(4)),
        invert: Boolean(invInput.checked),
      };
    }
    return { channels, save: Boolean(save) };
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

    const rc2 = state.rc2 || {};
    const modeMeta = STICK_MODE_META[rc2.stick_mode] || STICK_MODE_META.mode2;
    if (el.pillStickMode) el.pillStickMode.textContent = modeMeta.badge;
    if (el.pillCsc) {
      const showCsc = Boolean(rc2.csc_active);
      el.pillCsc.classList.toggle("hidden", !showCsc);
      el.pillCsc.textContent = `CSC ${Math.round((rc2.csc_progress || 0) * 100)}%`;
    }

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

  function updateRC2ControlsUI(rc2) {
    if (!rc2) return;
    document.querySelectorAll("[data-flight-mode]").forEach((btn) => {
      btn.classList.toggle("active", btn.dataset.flightMode === rc2.flight_mode);
    });
    document.querySelectorAll("[data-stick-mode]").forEach((btn) => {
      btn.classList.toggle("active", btn.dataset.stickMode === rc2.stick_mode);
    });

    if (el.btnRth) {
      el.btnRth.classList.toggle("active", Boolean(rc2.rth_active));
      el.btnRth.textContent = rc2.rth_active ? "RTH ATIVO (Cancelar)" : "RTH (Home)";
    }
    if (el.inputRthAlt && document.activeElement !== el.inputRthAlt) {
      el.inputRthAlt.value = String(rc2.rth_altitude_m ?? 20);
    }
    if (el.btnFocus) {
      el.btnFocus.classList.toggle("ok", true);
      el.btnFocus.classList.toggle("active", Boolean(rc2.focus_locked));
      el.btnFocus.textContent = rc2.focus_locked ? "Foco AF (Travado)" : "Foco (AF)";
    }
    if (el.photoCount) {
      el.photoCount.textContent = String(rc2.photo_count ?? 0);
    }
    if (el.btnRecord && el.recordLabel) {
      const rec = Boolean(rc2.recording);
      el.btnRecord.classList.toggle("active", rec);
      el.recordLabel.textContent = rec
        ? `REC ${formatTimer(rc2.record_elapsed_s)}`
        : "Gravar REC";
    }
    if (el.btnCamMode) {
      const isVid = rc2.camera_mode === "VIDEO";
      el.btnCamMode.textContent = isVid ? "Modo: Vídeo" : "Modo: Foto";
      el.btnCamMode.classList.toggle("accent", isVid);
    }
    syncSelect(el.selectPhotoInterval, String(rc2.photo_interval_s ?? 0));

    if (el.opsScenarioTag) {
      el.opsScenarioTag.textContent = `Cenário ativo: ${rc2.scenario || "LIVRE"}`;
    }
    document.querySelectorAll("[data-scenario]").forEach((btn) => {
      btn.classList.toggle("active", btn.dataset.scenario === (rc2.scenario || "LIVRE"));
    });
    const windLevelSpeeds = [0, 4, 8, 12];
    const windSpeedVal = rc2.wind_speed_ms != null ? Number(rc2.wind_speed_ms) : (windLevelSpeeds[rc2.wind_level ?? 0] ?? 0);
    if (el.rangeWindSpeed && document.activeElement !== el.rangeWindSpeed) {
      el.rangeWindSpeed.value = String(windSpeedVal);
    }
    if (el.inputWindSpeed && document.activeElement !== el.inputWindSpeed) {
      el.inputWindSpeed.value = String(windSpeedVal);
    }
    if (el.inputWindDir && document.activeElement !== el.inputWindDir) {
      el.inputWindDir.value = String(rc2.wind_dir_deg ?? 45);
    }
    if (rc2.battery_override_pct != null) {
      if (el.rangeBatteryPct && document.activeElement !== el.rangeBatteryPct) {
        el.rangeBatteryPct.value = String(rc2.battery_override_pct);
      }
      if (el.inputBatteryPct && document.activeElement !== el.inputBatteryPct) {
        el.inputBatteryPct.value = String(rc2.battery_override_pct);
      }
    }
    if (el.btnToggleGnss) {
      const gnssOn = rc2.gnss_enabled !== false;
      el.btnToggleGnss.classList.toggle("ok", gnssOn);
      el.btnToggleGnss.classList.toggle("active", gnssOn);
      el.btnToggleGnss.classList.toggle("warn", !gnssOn);
      el.btnToggleGnss.textContent = gnssOn ? "GNSS: ON" : "ATTI (Sem GNSS)";
    }
    if (el.btnToggleApas) {
      const apasOn = rc2.apas_enabled !== false;
      el.btnToggleApas.classList.toggle("ok", apasOn);
      el.btnToggleApas.classList.toggle("active", apasOn);
      el.btnToggleApas.textContent = apasOn ? "APAS: ON" : "APAS: OFF";
    }
    syncSelect(el.selectFailsafeAction, rc2.failsafe_action || "RTH");

    syncSelect(el.selectC1, rc2.c1_action);
    syncSelect(el.selectC2, rc2.c2_action);
    const trigMode = rc2.dial_trigger_mode || "flick";
    document.querySelectorAll("[data-dial-trigger-mode]").forEach((btn) => {
      btn.classList.toggle("active", btn.dataset.dialTriggerMode === trigMode);
    });
    const bindings = rc2.dial_bindings || {};
    for (const key of ["dial_l_neg", "dial_l_pos", "dial_r_neg", "dial_r_pos"]) {
      syncSelect(document.getElementById(`select-${key}`), bindings[key]);
    }
  }

  function updateHardwareUI(info) {
    if (!info) return;
    if (el.hwModelTag) el.hwModelTag.textContent = info.model_code ? info.model_code.toUpperCase() : "DJI RC 2";
    if (el.hwModelName) el.hwModelName.textContent = info.model_name || "DJI RC 2";
    if (el.hwMapStatus) {
      el.hwMapStatus.textContent = info.button_map_loaded
        ? `Ativo (${info.rule_count} regra(s))`
        : "Não carregado (use --probe)";
    }
    if (el.hwOtherTotal) el.hwOtherTotal.textContent = String(info.total_other_packets ?? 0);
    if (el.hwCmds) {
      const cmds = info.seen_commands || {};
      const entries = Object.entries(cmds);
      if (entries.length === 0) {
        el.hwCmds.innerHTML = `<span class="meta-label">Aguardando tráfego DUML passivo (00/81, 00/82, 09/43)…</span>`;
      } else {
        el.hwCmds.innerHTML = entries
          .map(
            ([cmd, meta]) =>
              `<div class="hw-cmd-row"><span>${cmd} (${meta.sender}→${meta.receiver})</span><span>${meta.count}x · ${meta.last_len}B</span></div>`
          )
          .join("");
      }
    }
  }

  function updateStickReadout(ch, data) {
    const pctEl = document.getElementById(`val-${ch}-pct`);
    const subEl = document.getElementById(`val-${ch}-sub`);
    if (!pctEl || !subEl || !data) return;
    pctEl.textContent = pctText(data.norm);
    subEl.textContent = `raw ${rawText(data.raw)} · out ${data.out}`;
  }

  function updateStickHeaders(stickMode) {
    const meta = STICK_MODE_META[stickMode] || STICK_MODE_META.mode2;
    if (el.leftTitle) el.leftTitle.textContent = meta.leftTitle;
    if (el.leftAxes) el.leftAxes.textContent = meta.leftAxes;
    if (el.rightTitle) el.rightTitle.textContent = meta.rightTitle;
    if (el.rightAxes) el.rightAxes.textContent = meta.rightAxes;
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
    const rc2 = state.rc2 || {};
    updateStickHeaders(rc2.stick_mode);
    updateStickReadout("throttle", ch.throttle);
    updateStickReadout("yaw", ch.yaw);
    updateStickReadout("pitch", ch.pitch);
    updateStickReadout("roll", ch.roll);
    updateDial("left_dial", ch.left_dial);
    updateDial("right_dial", ch.right_dial);
    updateButtons(state.buttons);
    updateRC2ControlsUI(rc2);
    syncCalibrationRows(state.calibration);
    updateHardwareUI(state.device_info);
    updateTable(ch);

    const meta = STICK_MODE_META[rc2.stick_mode] || STICK_MODE_META.mode2;
    const lx = ch[meta.leftX[0]];
    const ly = ch[meta.leftY[0]];
    const rx = ch[meta.rightX[0]];
    const ry = ch[meta.rightY[0]];
    if (lx && ly) pushTrail("left", lx.norm, ly.norm);
    if (rx && ry) pushTrail("right", rx.norm, ry.norm);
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

    ctx.strokeStyle = "#29384d";
    ctx.lineWidth = 1.5;
    ctx.strokeRect(pad, pad, span, span);

    ctx.beginPath();
    ctx.arc(cx, cy, half, 0, Math.PI * 2);
    ctx.strokeStyle = "rgba(56, 189, 248, 0.16)";
    ctx.stroke();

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
    const rc2 = latestState?.rc2 || {};
    const failsafe = Boolean(latestState?.failsafe ?? true);
    const halfThr = Boolean(latestState?.throttle_half);
    const meta = STICK_MODE_META[rc2.stick_mode] || STICK_MODE_META.mode2;

    drawGimbal(
      el.leftCanvas,
      ch[meta.leftX[0]]?.norm ?? 0,
      ch[meta.leftY[0]]?.norm ?? (meta.leftY[0] === "throttle" ? -1 : 0),
      trails.left,
      { failsafe, halfThrottleHint: halfThr && meta.leftY[0] === "throttle" }
    );
    drawGimbal(
      el.rightCanvas,
      ch[meta.rightX[0]]?.norm ?? 0,
      ch[meta.rightY[0]]?.norm ?? (meta.rightY[0] === "throttle" ? -1 : 0),
      trails.right,
      { failsafe, halfThrottleHint: halfThr && meta.rightY[0] === "throttle" }
    );
    requestAnimationFrame(renderLoop);
  }

  function bindUIEvents() {
    populateActionSelect(el.selectC1);
    populateActionSelect(el.selectC2);
    for (const key of ["dial_l_neg", "dial_l_pos", "dial_r_neg", "dial_r_pos"]) {
      populateActionSelect(document.getElementById(`select-${key}`));
    }

    document.querySelectorAll("[data-flight-mode]").forEach((btn) => {
      btn.addEventListener("click", () => {
        postJson("/api/rc2/control", { flight_mode: btn.dataset.flightMode }, el.rc2Feedback);
      });
    });

    document.querySelectorAll("[data-stick-mode]").forEach((btn) => {
      btn.addEventListener("click", () => {
        postJson("/api/rc2/control", { stick_mode: btn.dataset.stickMode, save_prefs: true }, el.calSaveStatus);
      });
    });

    el.btnPause?.addEventListener("click", () => postJson("/api/rc2/control", { action: "flight_pause" }, el.rc2Feedback));
    el.btnRth?.addEventListener("click", () => postJson("/api/rc2/control", { action: "toggle_rth" }, el.rc2Feedback));
    el.btnSetHome?.addEventListener("click", () => postJson("/api/rc2/control", { action: "set_home" }, el.rc2Feedback));
    el.inputRthAlt?.addEventListener("change", () => {
      const val = Math.max(5, Math.min(120, Number(el.inputRthAlt.value) || 20));
      postJson("/api/rc2/control", { rth_altitude_m: val, save_prefs: true }, el.rc2Feedback);
    });

    el.btnCamMode?.addEventListener("click", () => postJson("/api/rc2/control", { action: "toggle_camera_mode" }, el.rc2Feedback));
    el.selectPhotoInterval?.addEventListener("change", () =>
      postJson("/api/rc2/control", { photo_interval_s: Number(el.selectPhotoInterval.value) || 0 }, el.rc2Feedback)
    );
    el.btnFocus?.addEventListener("click", () => postJson("/api/rc2/control", { action: "toggle_focus" }, el.rc2Feedback));
    el.btnShutter?.addEventListener("click", () => postJson("/api/rc2/control", { action: "take_photo" }, el.rc2Feedback));
    el.btnRecord?.addEventListener("click", () => postJson("/api/rc2/control", { action: "toggle_record" }, el.rc2Feedback));

    document.querySelectorAll("[data-scenario]").forEach((btn) => {
      btn.addEventListener("click", () => {
        postJson("/api/rc2/control", { scenario: btn.dataset.scenario }, el.rc2Feedback);
      });
    });
    const sendWindSpeed = (rawVal) => {
      const val = Math.max(0, Math.min(25, Number(rawVal) || 0));
      if (el.rangeWindSpeed) el.rangeWindSpeed.value = String(val);
      if (el.inputWindSpeed) el.inputWindSpeed.value = String(val);
      postJson("/api/rc2/control", { wind_speed_ms: val }, el.rc2Feedback);
    };
    el.rangeWindSpeed?.addEventListener("input", () => {
      if (el.inputWindSpeed) el.inputWindSpeed.value = el.rangeWindSpeed.value;
    });
    el.rangeWindSpeed?.addEventListener("change", () => sendWindSpeed(el.rangeWindSpeed.value));
    el.inputWindSpeed?.addEventListener("change", () => sendWindSpeed(el.inputWindSpeed.value));
    el.btnApplyWindSpeed?.addEventListener("click", () => sendWindSpeed(el.inputWindSpeed?.value));

    el.inputWindDir?.addEventListener("change", () =>
      postJson("/api/rc2/control", { wind_dir_deg: Number(el.inputWindDir.value) || 0 }, el.rc2Feedback)
    );
    el.btnToggleGnss?.addEventListener("click", () => {
      const cur = latestState?.rc2?.gnss_enabled !== false;
      postJson("/api/rc2/control", { gnss_enabled: !cur }, el.rc2Feedback);
    });
    el.btnToggleApas?.addEventListener("click", () => {
      const cur = latestState?.rc2?.apas_enabled !== false;
      postJson("/api/rc2/control", { apas_enabled: !cur }, el.rc2Feedback);
    });
    el.selectFailsafeAction?.addEventListener("change", () =>
      postJson("/api/rc2/control", { failsafe_action: el.selectFailsafeAction.value, save_prefs: true }, el.rc2Feedback)
    );
    document.getElementById("btn-inject-signal-loss")?.addEventListener("click", () =>
      postJson("/api/rc2/control", { action: "inject_signal_loss" }, el.rc2Feedback)
    );
    const sendBatteryPct = (rawVal) => {
      const val = Math.max(0, Math.min(100, Number(rawVal) || 0));
      if (el.rangeBatteryPct) el.rangeBatteryPct.value = String(val);
      if (el.inputBatteryPct) el.inputBatteryPct.value = String(val);
      postJson("/api/rc2/control", { battery_override_pct: val }, el.rc2Feedback);
    };
    el.rangeBatteryPct?.addEventListener("input", () => {
      if (el.inputBatteryPct) el.inputBatteryPct.value = el.rangeBatteryPct.value;
    });
    el.rangeBatteryPct?.addEventListener("change", () => sendBatteryPct(el.rangeBatteryPct.value));
    el.inputBatteryPct?.addEventListener("change", () => sendBatteryPct(el.inputBatteryPct.value));
    el.btnApplyBattery?.addEventListener("click", () => sendBatteryPct(el.inputBatteryPct?.value));

    document.getElementById("btn-gimbal-toggle")?.addEventListener("click", () =>
      postJson("/api/rc2/control", { action: "gimbal_recenter_90" }, el.rc2Feedback)
    );
    document.getElementById("btn-zoom-reset")?.addEventListener("click", () =>
      postJson("/api/rc2/control", { action: "zoom_reset" }, el.rc2Feedback)
    );
    document.getElementById("btn-arm-toggle")?.addEventListener("click", () =>
      postJson("/api/rc2/control", { action: "toggle_arm" }, el.rc2Feedback)
    );
    document.getElementById("btn-reset-drone")?.addEventListener("click", () =>
      postJson("/api/rc2/control", { action: "reset_drone" }, el.rc2Feedback)
    );

    document.getElementById("btn-c1")?.addEventListener("click", () =>
      postJson("/api/rc2/control", { action: "press_c1" }, el.rc2Feedback)
    );
    document.getElementById("btn-c2")?.addEventListener("click", () =>
      postJson("/api/rc2/control", { action: "press_c2" }, el.rc2Feedback)
    );

    el.selectC1?.addEventListener("change", () =>
      postJson("/api/rc2/control", { c1_action: el.selectC1.value, save_prefs: true }, el.rc2Feedback)
    );
    el.selectC2?.addEventListener("change", () =>
      postJson("/api/rc2/control", { c2_action: el.selectC2.value, save_prefs: true }, el.rc2Feedback)
    );

    for (const key of ["dial_l_neg", "dial_l_pos", "dial_r_neg", "dial_r_pos"]) {
      const sel = document.getElementById(`select-${key}`);
      sel?.addEventListener("change", () =>
        postJson("/api/rc2/control", { dial_bindings: { [key]: sel.value }, save_prefs: true }, el.calSaveStatus)
      );
    }

    document.querySelectorAll("[data-dial-trigger-mode]").forEach((btn) => {
      btn.addEventListener("click", () => {
        postJson("/api/rc2/control", { dial_trigger_mode: btn.dataset.dialTriggerMode, save_prefs: true }, el.calSaveStatus);
      });
    });

    document.getElementById("btn-dial-preset")?.addEventListener("click", () =>
      postJson(
        "/api/rc2/control",
        {
          dial_trigger_mode: "flick",
          dial_bindings: {
            dial_l_neg: "toggle_rth",
            dial_l_pos: "flight_pause",
            dial_r_neg: "toggle_record",
            dial_r_pos: "take_photo",
          },
          save_prefs: true,
        },
        el.calSaveStatus
      )
    );

    document.getElementById("btn-dial-clear")?.addEventListener("click", () =>
      postJson(
        "/api/rc2/control",
        {
          dial_bindings: {
            dial_l_neg: "none",
            dial_l_pos: "none",
            dial_r_neg: "none",
            dial_r_pos: "none",
          },
          save_prefs: true,
        },
        el.calSaveStatus
      )
    );

    document.getElementById("btn-cal-apply")?.addEventListener("click", () =>
      postJson("/api/calibration", collectCalibrationPayload(false), el.calSaveStatus)
    );
    document.getElementById("btn-cal-save")?.addEventListener("click", () =>
      postJson("/api/calibration", collectCalibrationPayload(true), el.calSaveStatus)
    );
    document.getElementById("btn-cal-reset")?.addEventListener("click", () =>
      postJson("/api/calibration", { reset: true, save: false }, el.calSaveStatus)
    );

    document.getElementById("btn-copy-probe")?.addEventListener("click", async () => {
      const text = document.getElementById("probe-cmd")?.textContent || "sis-simulator --probe";
      try {
        await navigator.clipboard.writeText(text);
        el.calSaveStatus.textContent = "Comando --probe copiado";
      } catch {
        el.calSaveStatus.textContent = text;
      }
    });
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

  bindUIEvents();

  fetch("/api/state")
    .then((r) => (r.ok ? r.json() : null))
    .then((data) => {
      if (data) applyState(data);
    })
    .catch(() => {});

  connectSSE();
  requestAnimationFrame(renderLoop);
})();
