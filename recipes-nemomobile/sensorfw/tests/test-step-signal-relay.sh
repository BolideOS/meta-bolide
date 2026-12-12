#!/usr/bin/env bash
set -Eeuo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source_dir="${1:-}"
build_dir=""

usage() {
    cat <<'EOF'
Usage: test-step-signal-relay.sh SENSORFW_SOURCE_DIR

Compile the pinned patched step-counter adaptor and verify its
StepCounterChanged(Unsigned) relay on a private D-Bus session.
EOF
}

cleanup() {
    if [[ -n "$build_dir" && -d "$build_dir" ]]; then
        rm -rf -- "$build_dir"
    fi
}
trap cleanup EXIT

if [[ -z "$source_dir" ]]; then
    usage
    exit 2
fi
source_dir="$(readlink -f -- "$source_dir")"
[[ -f "$source_dir/sensors/stepcountersensor/stepcountersensor.cpp" &&
   -f "$source_dir/sensors/stepcountersensor/stepcountersensor_a.cpp" &&
   -f "$source_dir/datatypes/unsigned.cpp" ]] ||
    { printf 'SensorFW source tree is incomplete: %s\n' "$source_dir" >&2; exit 1; }

python3 - "$source_dir" <<'PY'
import pathlib
import sys

root = pathlib.Path(sys.argv[1])
channel = (root / "sensors/stepcountersensor/stepcountersensor.cpp").read_text()
adaptor = (root / "sensors/stepcountersensor/stepcountersensor_a.cpp").read_text()
emit = "emit StepCounterChanged(Unsigned(value));"
relay = (
    "connect(parent, SIGNAL(StepCounterChanged(Unsigned)),\n"
    "            this, SIGNAL(StepCounterChanged(Unsigned)));"
)
assert emit in channel and channel.index("if (changed)") < channel.index(emit)
assert relay in adaptor
PY

command -v qmake >/dev/null
command -v dbus-run-session >/dev/null
build_dir="$(mktemp -d /tmp/sensorfw-step-relay.XXXXXX)"
cd "$build_dir"
qmake "$script_dir/test-step-signal-relay.pro" \
    "SENSORFW_SOURCE=$source_dir"
make --quiet --jobs=2
dbus-run-session -- ./test-step-signal-relay
