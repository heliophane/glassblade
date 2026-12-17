#!/bin/bash
# Opt-in local Synapse and macOS Keychain test. Never use an installed account.
set -euo pipefail
cd "$(dirname "$0")/.."
export MATRIX_TEST_DOCKER_CONTEXT="${MATRIX_TEST_DOCKER_CONTEXT:-$(docker context show)}"
compose=(docker --context "$MATRIX_TEST_DOCKER_CONTEXT" compose -f tests/integration/compose.yaml)
case "$(docker context inspect "$MATRIX_TEST_DOCKER_CONTEXT" --format '{{.Endpoints.docker.Host}}')" in
    unix://*) ;;
    *) echo "Use a local Docker context." >&2; exit 1 ;;
esac
if [[ -n "$("${compose[@]}" ps --status running -q synapse)" ]]; then
    echo "The integration fixture is already running." >&2
    exit 1
fi
trap '"${compose[@]}" stop synapse' EXIT
bash tests/integration/run.sh up
"${compose[@]}" exec -T synapse python /bootstrap.py register-pair
"${compose[@]}" exec -T synapse python - seed < tests/integration/glassblade.py
GLASSBLADE_INTEGRATION=1 bash macos/test-glassblade.sh
"${compose[@]}" exec -T synapse python - verify < tests/integration/glassblade.py
