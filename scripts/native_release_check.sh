#!/bin/bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ARTIFACTS="$PROJECT_ROOT/qa-artifacts"
SHOULD_TEST=true
SHOULD_RENDER_PREVIEWS=true
SHOULD_PACKAGE=true

usage() {
  printf 'Usage: %s [--skip-previews | --only-tests | --only-package]\n' "$0" >&2
  exit 2
}

# CI runs --only-tests and --only-package on separate Macs. Together they cover
# everything --skip-previews does.
[[ $# -le 1 ]] || usage
case "${1:-}" in
  '') ;;
  --skip-previews) SHOULD_RENDER_PREVIEWS=false ;;
  --only-tests) SHOULD_RENDER_PREVIEWS=false; SHOULD_PACKAGE=false ;;
  --only-package) SHOULD_RENDER_PREVIEWS=false; SHOULD_TEST=false ;;
  *) usage ;;
esac

cd "$PROJECT_ROOT"

if [[ "$SHOULD_TEST" == true ]]; then
  "$PROJECT_ROOT/scripts/test_tooling.sh"
  "$PROJECT_ROOT/scripts/test.sh"
  swift build -Xswiftc -warnings-as-errors
  DEBUG_BIN_PATH="$(swift build --show-bin-path)"
  # These modes use synthetic fixtures; never substitute --doctor or a bare launch.
  "$DEBUG_BIN_PATH/SecondWind" --self-test
  if [[ "$SHOULD_RENDER_PREVIEWS" == true ]]; then
    mkdir -p "$ARTIFACTS"
    "$DEBUG_BIN_PATH/SecondWind" --render-all-previews "$ARTIFACTS"
    for preview in onboarding onboarding-error connect paused healthy near redeemed auth-error overview claude-low claude-signin \
      monitor-low weekly-only monthly-only freshness inventory used-exact settings settings-denied rename remove reveal provider-failed usage-blocked \
      add-waiting add-already-added add-private-window add-connected add-connected-claude \
      remote remote-stale settings-sync remote-read-only remote-merged remote-remove remote-removing antigravity; do
      test -s "$ARTIFACTS/$preview.png"
    done
  fi
fi

if [[ "$SHOULD_PACKAGE" == true ]]; then
  "$PROJECT_ROOT/scripts/package_app.sh"
  codesign --verify --deep --strict "$PROJECT_ROOT/dist/Second Wind.app"
fi

printf 'Offline native release checks passed (tests: %s, previews: %s, package: %s).\n' \
  "$SHOULD_TEST" "$SHOULD_RENDER_PREVIEWS" "$SHOULD_PACKAGE"
