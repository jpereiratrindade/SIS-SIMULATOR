#!/usr/bin/env bash
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
if [[ -n ${GODOT_BIN:-} ]]; then godot_bin=$GODOT_BIN
elif command -v godot4 >/dev/null; then godot_bin=godot4
elif command -v godot >/dev/null; then godot_bin=godot
else echo 'Godot 4 não encontrado; defina GODOT_BIN.' >&2; exit 1; fi
version=$("$godot_bin" --version)
[[ $version =~ ^4\.([3-9]|[1-9][0-9]+)\. ]] || { echo "Godot 4.3+ necessário: $version" >&2; exit 1; }
exec "$godot_bin" --path "$root/flight_lab" --rendering-method "${FLIGHT_RENDERER:-forward_plus}" -- "$@"
