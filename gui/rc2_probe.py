"""Safe passive hardware probe and DUML delta analyzer for DJI RC 2 physical buttons/switches."""
import argparse
import json
import os
import shutil
import subprocess
import sys
import time
from collections import defaultdict
from pathlib import Path

from gui import rc2_compat, rc2_features

_CONFIG_DIR = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "rc2-joystick"
DEFAULT_PROBE_REPORT_PATH = _CONFIG_DIR / "probe_report.json"
_IDLE_HEARTBEATS = {"00/81", "00/82", "09/43"}

PROBE_PROMPTS = [
    ("flight_mode_C", "Coloque a chave de modo de voo em C (CINE)"),
    ("flight_mode_N", "Coloque a chave de modo de voo em N (NORMAL)"),
    ("flight_mode_S", "Coloque a chave de modo de voo em S (SPORT)"),
    ("flight_pause", "Segure ou pressione o botão Flight Pause"),
    ("rth", "Segure o botão RTH (ou pressione pause/RTH)"),
    ("record", "Pressione o botão Gravar (REC)"),
    ("focus", "Pressione levemente o botão Foco/Obturador (meio curso)"),
    ("shutter", "Pressione totalmente o botão Obturador (Foto)"),
    ("c1", "Pressione o botão C1 (traseiro esquerdo)"),
    ("c2", "Pressione o botão C2 (traseiro direito)"),
]


def _normalize_packet(pkt):
    """Return (cmd_key, bytes_payload) from a DUML Packet, tuple, or dict."""
    if isinstance(pkt, tuple) and len(pkt) == 2:
        return str(pkt[0]).lower(), bytes(pkt[1])
    if isinstance(pkt, dict):
        payload = pkt.get("payload", b"")
        if isinstance(payload, str):
            payload = bytes.fromhex(payload.replace(" ", ""))
        return str(pkt["cmd"]).lower(), bytes(payload)
    return f"{pkt.cmd_set:02x}/{pkt.cmd_id:02x}", bytes(pkt.payload)


def _group_by_cmd(packets):
    grouped = defaultdict(list)
    for pkt in packets:
        cmd, payload = _normalize_packet(pkt)
        grouped[cmd].append(payload)
    return grouped


def analyze_packet_deltas(baseline_packets, active_packets):
    """Compare active DUML packets against baseline packets, grouped by cmd_set/cmd_id."""
    base_map = _group_by_cmd(baseline_packets)
    act_map = _group_by_cmd(active_packets)

    new_commands = {}
    changed_bytes = []

    for cmd, payloads in sorted(act_map.items()):
        if cmd not in base_map:
            new_commands[cmd] = {
                "count": len(payloads),
                "sample_hex": payloads[0][:32].hex(" "),
            }
            continue

        base_payloads = base_map[cmd]
        min_len = min(
            min(len(p) for p in base_payloads),
            min(len(p) for p in payloads),
        )
        for off in range(min_len):
            base_vals = sorted({p[off] for p in base_payloads})
            act_vals = sorted({p[off] for p in payloads})
            if set(act_vals) == set(base_vals):
                continue
            xor_mask = 0
            for b in base_vals:
                for a in act_vals:
                    xor_mask |= b ^ a
            changed_bytes.append({
                "cmd": cmd,
                "offset": off,
                "baseline_values": base_vals,
                "active_values": act_vals,
                "xor_mask": xor_mask,
                "is_single_bit": xor_mask != 0 and (xor_mask & (xor_mask - 1)) == 0,
            })

    return {
        "baseline_counts": {k: len(v) for k, v in sorted(base_map.items())},
        "active_counts": {k: len(v) for k, v in sorted(act_map.items())},
        "new_commands": new_commands,
        "changed_bytes": changed_bytes,
    }


def generate_button_map(control_findings):
    """Build a button_map.json dict from deterministic single-bit or enum control findings."""
    rules = []
    mode_candidates = {}

    for ctrl, finding in sorted(control_findings.items()):
        if ctrl in ("flight_mode_C", "flight_mode_N", "flight_mode_S"):
            mode_label = {"flight_mode_C": "CINE", "flight_mode_N": "NORMAL", "flight_mode_S": "SPORT"}[ctrl]
            for item in finding.get("changed_bytes", []):
                if len(item["active_values"]) == 1:
                    key = (item["cmd"], item["offset"])
                    mode_candidates.setdefault(key, {})[str(item["active_values"][0])] = mode_label
            continue

        if ctrl not in rc2_features.PHYSICAL_CONTROLS:
            continue

        single_bits = [
            item for item in finding.get("changed_bytes", [])
            if item.get("is_single_bit")
            and len(item.get("baseline_values", [])) == 1
            and len(item.get("active_values", [])) == 1
            and item["cmd"] != "06/01"
        ]
        if len(single_bits) == 1:
            item = single_bits[0]
            base_v = item["baseline_values"][0]
            act_v = item["active_values"][0]
            mask = item["xor_mask"]
            rules.append({
                "control": ctrl,
                "cmd": item["cmd"],
                "offset": item["offset"],
                "mask": mask,
                "mode": "bitmask",
                "active_low": bool((base_v & mask) and not (act_v & mask)),
            })

    for (cmd, off), values in sorted(mode_candidates.items()):
        if cmd != "06/01" and len(values) >= 2:
            rules.append({
                "control": "flight_mode",
                "cmd": cmd,
                "offset": off,
                "mask": 255,
                "mode": "enum",
                "values": values,
            })
            break

    return {"version": 1, "rules": rules}


def inspect_stick_reply_anomaly(payload):
    """Return anomaly metadata if a 06/01 reply differs from the expected 19-byte status=0 frame."""
    data = bytes(payload)
    if len(data) != 19:
        return {
            "reason": "unexpected_length",
            "length": len(data),
            "status": data[0] if data else None,
            "hex": data.hex(" "),
        }
    if data[0] != 0:
        return {
            "reason": "nonzero_status",
            "length": len(data),
            "status": data[0],
            "hex": data.hex(" "),
        }
    return None


def run_live_watch(engine, rc, seconds, sim=False):
    """Watch EP 0x81 in real time while polling 06/01, printing any non-heartbeat packets or anomalies."""
    duration = max(1.0, float(seconds))
    rate = 50.0
    period = 1.0 / rate
    start_skipped = rc.parser.skipped

    if sim:
        print("Enviando modo simulador (06/24 01)...", flush=True)
        rc.send(engine.rc2link.SIM_MODE_ON)
        time.sleep(0.2)

    print(
        f"Monitorando pacotes ao vivo por {duration:.1f} s...\n"
        "Pressione agora no controle: FOTO (Obturador), FILMAGEM (REC), HOME/RTH, C1/C2 e chave C/N/S!",
        flush=True,
    )

    seen_commands = {}
    anomalies = []
    non_heartbeat_events = []
    stick_replies = 0
    t0 = time.monotonic()
    deadline = t0 + duration

    while time.monotonic() < deadline:
        loop_start = time.monotonic()
        rc.send(engine.rc2link.STICK_REQUEST)
        for p in rc.packets(timeout_ms=20):
            elapsed = round(time.monotonic() - t0, 3)
            if engine.rc2link.is_stick_reply(p):
                stick_replies += 1
                anom = inspect_stick_reply_anomaly(p.payload)
                if anom is not None:
                    anom["t_s"] = elapsed
                    anomalies.append(anom)
                    print(
                        f"[{elapsed:6.2f}s] ANOMALIA 06/01: {anom['reason']} len={anom['length']} "
                        f"status={anom['status']} payload={anom['hex']}",
                        flush=True,
                    )
                continue

            cmd_key = f"{p.cmd_set:02x}/{p.cmd_id:02x}"
            seen_commands[cmd_key] = seen_commands.get(cmd_key, 0) + 1
            if cmd_key not in _IDLE_HEARTBEATS:
                entry = {
                    "t_s": elapsed,
                    "cmd": cmd_key,
                    "sender": f"{p.sender:02x}",
                    "receiver": f"{p.receiver:02x}",
                    "type": f"{p.cmd_type:02x}",
                    "len": len(p.payload),
                    "payload": bytes(p.payload).hex(" "),
                }
                non_heartbeat_events.append(entry)
                print(
                    f"[{elapsed:6.2f}s] NOVO PACOTE {entry['sender']}->{entry['receiver']} "
                    f"cmd={cmd_key} payload={entry['payload']}",
                    flush=True,
                )

        time.sleep(max(0.0, period - (time.monotonic() - loop_start)))

    skipped_bytes = rc.parser.skipped - start_skipped
    print(
        f"\nFim do live-watch: {stick_replies} respostas 06/01, "
        f"{len(non_heartbeat_events)} pacotes novos fora de {_IDLE_HEARTBEATS}, "
        f"{len(anomalies)} anomalias 06/01, {skipped_bytes} bytes não-DUML ignorados.",
        flush=True,
    )
    return {
        "duration_s": duration,
        "stick_replies": stick_replies,
        "seen_commands": seen_commands,
        "non_heartbeat_events": non_heartbeat_events[:100],
        "stick_anomalies": anomalies[:50],
        "skipped_non_duml_bytes": skipped_bytes,
    }


def _collect_window(engine, rc, seconds, rate=50.0):
    """Poll only allowlisted 06/01 requests while collecting all DUML packets received."""
    captured = []
    deadline = time.monotonic() + max(0.1, float(seconds))
    period = 1.0 / max(1.0, float(rate))
    while time.monotonic() < deadline:
        t0 = time.monotonic()
        rc.send(engine.rc2link.STICK_REQUEST)
        for p in rc.packets(timeout_ms=20):
            if not engine.rc2link.is_stick_reply(p):
                captured.append(p)
        time.sleep(max(0.0, period - (time.monotonic() - t0)))
    return captured


def _check_adb_readonly():
    adb_bin = shutil.which("adb")
    if not adb_bin:
        return {"available": False, "detail": "adb not installed in PATH"}
    try:
        proc = subprocess.run(
            [adb_bin, "devices"],
            capture_output=True,
            text=True,
            timeout=3,
            check=False,
        )
        return {
            "available": proc.returncode == 0,
            "returncode": proc.returncode,
            "output": proc.stdout.strip(),
        }
    except (OSError, subprocess.SubprocessError) as exc:
        return {"available": False, "detail": str(exc)}


def run_probe(engine, args):
    """Run a safe passive USB/DUML probe session on a connected DJI RC 2."""
    report = {
        "timestamp": time.strftime("%Y-%m-%dT%H:%M:%S"),
        "engine_root": str(engine.root),
        "sim_mode": bool(getattr(args, "sim", False)),
        "adb": _check_adb_readonly() if args.adb_check else None,
        "findings": {},
        "generated_map": {"version": 1, "rules": []},
    }

    try:
        rc = rc2_compat.open_rc2(engine)
    except engine.rc2link.NotFound as exc:
        sys.exit(str(exc))

    try:
        if getattr(args, "live_watch", False):
            report["findings"]["live_watch"] = run_live_watch(
                engine,
                rc,
                seconds=getattr(args, "seconds", 15.0),
                sim=bool(getattr(args, "sim", False)),
            )
        else:
            if getattr(args, "sim", False):
                print("Enviando modo simulador (06/24 01)...", flush=True)
                rc.send(engine.rc2link.SIM_MODE_ON)
                time.sleep(0.2)

            print("Capturando linha de base (2.0 s) sem tocar nos botões...", flush=True)
            baseline = _collect_window(engine, rc, 2.0)

            if args.passive_seconds > 0:
                print(f"Escuta passiva por {args.passive_seconds:.1f} s...", flush=True)
                active = _collect_window(engine, rc, args.passive_seconds)
                report["findings"]["passive"] = analyze_packet_deltas(baseline, active)
            else:
                for ctrl, prompt in PROBE_PROMPTS:
                    ans = input(f"\n[{ctrl}] {prompt}. Pressione Enter para capturar 2.0s (ou 's' para pular): ").strip().lower()
                    if ans == "s":
                        continue
                    active = _collect_window(engine, rc, 2.0)
                    delta = analyze_packet_deltas(baseline, active)
                    report["findings"][ctrl] = delta
                    print(
                        f"  novos cmds={len(delta['new_commands'])}, bytes alterados={len(delta['changed_bytes'])}",
                        flush=True,
                    )
    finally:
        rc.close()

    generated = generate_button_map(report["findings"])
    report["generated_map"] = generated

    out_path = Path(args.out).expanduser()
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(f"\nRelatório salvo em: {out_path}")

    if args.write_map:
        if generated["rules"]:
            map_path = rc2_features.DEFAULT_BUTTON_MAP_PATH
            map_path.parent.mkdir(parents=True, exist_ok=True)
            map_path.write_text(json.dumps(generated, indent=2) + "\n", encoding="utf-8")
            print(f"button_map.json gerado com {len(generated['rules'])} regra(s): {map_path}")
        else:
            print("Nenhuma regra determinística encontrada fora de 06/01; button_map.json não foi alterado.")


def build_parser():
    ap = argparse.ArgumentParser(
        prog="rc2_probe_controls.py",
        description="Sonda passiva e segura para mapear botões físicos do DJI RC 2 (envia apenas 06/01).",
    )
    ap.add_argument(
        "--engine-root",
        type=Path,
        default=None,
        help=f"caminho do repositório dji-rc2-linux-joystick (padrão {rc2_compat.DEFAULT_ENGINE_ROOT})",
    )
    ap.add_argument(
        "--live-watch",
        action="store_true",
        help="monitora em tempo real qualquer pacote fora dos heartbeats ou anomalias em 06/01 enquanto você aperta os botões",
    )
    ap.add_argument(
        "--seconds",
        type=float,
        default=15.0,
        help="duração do --live-watch em segundos (padrão 15)",
    )
    ap.add_argument(
        "--passive-seconds",
        type=float,
        default=0.0,
        help="executa captura passiva não-interativa por N segundos",
    )
    ap.add_argument(
        "--adb-check",
        action="store_true",
        help="verifica apenas se existe interface adb autorizada (somente leitura)",
    )
    ap.add_argument(
        "--sim",
        action="store_true",
        help="envia 06/24 01 (simulator mode) antes de capturar pacotes passivos",
    )
    ap.add_argument(
        "--write-map",
        action="store_true",
        help=f"grava regras detectadas em {rc2_features.DEFAULT_BUTTON_MAP_PATH}",
    )
    ap.add_argument(
        "--out",
        type=Path,
        default=DEFAULT_PROBE_REPORT_PATH,
        help=f"arquivo JSON de saída do relatório (padrão {DEFAULT_PROBE_REPORT_PATH})",
    )
    return ap


def main(argv=None):
    args = build_parser().parse_args(argv)
    try:
        engine = rc2_compat.load_engine(args.engine_root)
    except FileNotFoundError as exc:
        sys.exit(str(exc))
    run_probe(engine, args)


if __name__ == "__main__":
    main()
