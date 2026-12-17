#!/usr/bin/env bash
# Build one shared image and install launchers without overwriting legacy commands.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

CONTEXT="${AGENT_BOX_CONTEXT:-rootless}"
IMAGE="${AGENT_BOX_IMAGE:-agent-box}"
LINKS_ONLY=0
BUILD_ARGS=()
for arg in "$@"; do
  if [[ "$arg" == --links-only ]]; then LINKS_ONLY=1
  else BUILD_ARGS+=("$arg")
  fi
done

if [[ "$LINKS_ONLY" == 0 ]]; then
  docker context inspect "$CONTEXT" >/dev/null 2>&1 || {
    printf "Rootless Docker context '%s' not found. See README.\n" "$CONTEXT" >&2
    exit 1
  }
  security_options="$(docker --context "$CONTEXT" info --format '{{json .SecurityOptions}}')"
  [[ "$security_options" == *rootless* ]] || {
    printf "Refusing non-rootless Docker context '%s'.\n" "$CONTEXT" >&2
    exit 1
  }
  docker --context "$CONTEXT" build -t "$IMAGE" "${BUILD_ARGS[@]}" .
fi
if [[ ! -f .env ]]; then
  cp .env.example .env
  printf 'Created %s/.env\n' "$PWD"
fi

mkdir -p "$HOME/bin"
install_link() {
  local name="$1" target existing
  target="$HOME/bin/$name"
  if [[ -L "$target" ]]; then
    existing="$(readlink -f "$target" 2>/dev/null || true)"
    if [[ "$existing" == "$PWD/agent-box" ]]; then return 0; fi
  fi
  if [[ -e "$target" || -L "$target" ]]; then
    printf 'Keeping existing %s (use %s directly, or explicitly replace symlink).\n' "$target" "$PWD/agent-box" >&2
    return 0
  fi
  # If an old launcher exists elsewhere on PATH, don't shadow it with our own.
  if command -v "$name" >/dev/null 2>&1; then
    printf 'Keeping existing command %s from PATH; not installing %s.\n' "$name" "$target" >&2
    return 0
  fi
  ln -s "$PWD/agent-box" "$target"
  printf 'Installed %s\n' "$target"
}

# The new Claude launcher always has a non-conflicting explicit name.
install_link agent-claude-box
install_link opencode-box
install_link codex-box
install_link antigravity-box
install_link agent-box
# Only claim the old short name if nobody already owns it.
install_link claude-box

case ":$PATH:" in
  *":$HOME/bin:"*) ;;
  *) printf 'Add ~/bin to PATH, e.g. export PATH="$HOME/bin:$PATH"\n' ;;
esac
