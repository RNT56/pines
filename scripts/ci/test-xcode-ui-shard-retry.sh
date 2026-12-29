#!/usr/bin/env bash
set -euo pipefail

root="$(git rev-parse --show-toplevel)"
cd "$root"

# The repository-wide ShellCheck invocation does not follow sourced files.
# shellcheck disable=SC1091
source scripts/ci/run-xcode-validation.sh

calls=0
# Invoked indirectly by run_ui_test_on_clone from the sourced validation script.
# shellcheck disable=SC2329
run_ui_test_clone_attempt() {
  calls=$((calls + 1))
  [ "$calls" -ge 2 ]
}

PINES_XCODE_UI_SHARD_ATTEMPTS=2 run_ui_test_on_clone base-id PinesUITests/PinesUITests/testRetry 1 >/dev/null 2>&1
if [ "$calls" -ne 2 ]; then
  echo "Expected a failed UI shard to retry exactly once on a fresh clone." >&2
  exit 1
fi

calls=0
run_ui_test_clone_attempt() {
  calls=$((calls + 1))
  return 65
}

status=0
PINES_XCODE_UI_SHARD_ATTEMPTS=2 run_ui_test_on_clone base-id PinesUITests/PinesUITests/testFailure 1 >/dev/null 2>&1 || status=$?
if [ "$status" -ne 65 ] || [ "$calls" -ne 2 ]; then
  echo "Expected a deterministic UI shard failure to fail after two fresh clones." >&2
  exit 1
fi

status=0
PINES_XCODE_UI_SHARD_ATTEMPTS=0 run_ui_test_on_clone base-id PinesUITests/PinesUITests/testInvalid 1 >/dev/null 2>&1 || status=$?
if [ "$status" -ne 2 ]; then
  echo "Expected invalid UI shard retry configuration to fail validation." >&2
  exit 1
fi

echo "Xcode UI shard retry tests passed."

# Exercise the real test selection with no Xcode, simulator, network or credentials.
simulator_id_file="$log_dir/test-partition-$$"
printf 'fake-device\n' > "$simulator_id_file"
# shellcheck disable=SC2329
prepare_test_simulator() { :; }
# shellcheck disable=SC2329
cleanup_test_simulator() { :; }
# shellcheck disable=SC2329
run_xcode_test_phase() { printf '%s\n' "$3"; }

export CI=false PINES_XCODE_UI_TEST_MODE=smoke PINES_SKIP_SIMULATOR_TEST_RUN=0
full="$(PINES_SMOKE_PART='' run_tests | sort)"
split="$(
  for part in smoke-1 smoke-2 smoke-3; do
    selection="$(PINES_SMOKE_PART="$part" run_tests)"
    expected=3
    if [ "$part" = smoke-3 ]; then expected=4; fi
    if [ "$(printf '%s\n' "$selection" | wc -l)" -ne "$expected" ]; then
      echo "Unexpected selection size for $part" >&2
      exit 1
    fi
    printf '%s\n' "$selection"
  done | sort
)"
if ! PINES_SMOKE_PART=smoke-1 run_tests | grep -Fx -- '-only-testing:PinesTests' >/dev/null; then
  echo "Expected the unit suite on smoke-1." >&2
  exit 1
fi
rm -f "$simulator_id_file"
if [ "$full" != "$split" ] || [ "$(printf '%s\n' "$full" | wc -l)" -ne 10 ]; then
  echo "Expected each UI smoke test and the unit suite exactly once." >&2
  exit 1
fi
if PINES_SMOKE_PART=smoke-4 run_ui_tests fake-device 2>/dev/null; then
  echo "Invalid smoke partition accepted." >&2
  exit 1
fi
echo "Xcode smoke partition tests passed."
