#!/usr/bin/env bash
set -euo pipefail

SCRIPT="$(dirname "$(dirname "$(readlink -f "$0")")")/agent-box"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/project" "$TMP/other" "$TMP/allowed" "$TMP/private" "$TMP/state"
git -C "$TMP/project" init -q
touch "$TMP/allowed/dataset.txt" "$TMP/private/credential.txt"
ln -s "$TMP/allowed/dataset.txt" "$TMP/project/data-link"
ln -s "$TMP/private/credential.txt" "$TMP/project/secret-link"
mkdir -p "$TMP/project/.venv"

launch() {
  (
    cd "$TMP/project"
    env AGENT_BOX_NVIM=0 AGENT_BOX_STATE_DIR="$TMP/state" "$SCRIPT" "$@"
  )
}

contains() {
  [[ "$1" == *"$2"* ]] || { printf 'Expected output containing: %s\n' "$2" >&2; exit 1; }
}
excludes() {
  [[ "$1" != *"$2"* ]] || { printf 'Unexpected output containing: %s\n' "$2" >&2; exit 1; }
}

out="$(launch opencode mounts)"
contains "$out" "$TMP/project"
excludes "$out" "$TMP/private"
excludes "$out" "$TMP/allowed"

out="$(AGENT_BOX_AUTO_MOUNTS=1 AGENT_BOX_AUTO_MOUNT_ROOTS="$TMP/allowed" launch opencode mounts 2>/dev/null)"
contains "$out" "$TMP/allowed/dataset.txt"
excludes "$out" "$TMP/private"
if printf '%s\n' "$out" | grep -Fxq "  $TMP/allowed"; then
  printf 'Auto-mount exposed the whole parent directory\n' >&2
  exit 1
fi

out="$(AGENT_BOX_DRY_RUN=1 launch opencode --add-dir "$TMP/other" --continue)"
contains "$out" "--cap-drop ALL"
contains "$out" "--pids-limit 256"
contains "$out" "opencode --continue"
excludes "$out" "opencode --add-dir"
contains "$out" "type=tmpfs"

out="$(AGENT_BOX_DRY_RUN=1 launch claude --add-dir "$TMP/other" --continue)"
contains "$out" "claude --add-dir"

# Codex must receive native flags but not our --add-dir launcher option.
out="$(AGENT_BOX_DRY_RUN=1 launch codex --add-dir "$TMP/other" login --device-auth)"
contains "$out" "codex login --device-auth"
excludes "$out" "codex --add-dir"
contains "$out" "-e CODEX_HOME=/box/.codex"
contains "$out" "$TMP/state/codex:/box"
contains "$out" "box-codex.md:/box/.codex/AGENTS.md:ro"
excludes "$out" "$TMP/state/opencode:/box"
excludes "$out" "$TMP/state/claude:/box"

out="$(AGENT_BOX_DRY_RUN=1 launch codex --sandbox workspace-write)"
contains "$out" "codex --sandbox workspace-write"
out="$(AGENT_BOX_PROFILE=restricted AGENT_BOX_DRY_RUN=1 launch codex resume)"
contains "$out" "codex resume"
if AGENT_BOX_PROFILE=restricted launch codex --add-dir "$TMP/other" >/dev/null 2>&1; then
  printf 'Restricted profile allowed Codex --add-dir\n' >&2
  exit 1
fi


if AGENT_BOX_PROFILE=restricted launch opencode --add-dir "$TMP/other" >/dev/null 2>&1; then
  printf 'Restricted profile allowed --add-dir\n' >&2
  exit 1
fi

# A mounts file inside the (agent-writable) project is ignored.
printf '../other:rw\n' > "$TMP/project/.agent-box.mounts"
out="$(launch opencode mounts 2>"$TMP/err")"
excludes "$out" "$TMP/other"
contains "$(cat "$TMP/err")" "ignoring agent-writable"
rm "$TMP/project/.agent-box.mounts"

# The real mounts file lives in agent state, named after the project root.
MOUNT_FILE="$TMP/state/mounts/project-$(printf '%s' "$TMP/project" | sha1sum | cut -c1-8).mounts"
mkdir -p "$TMP/state/mounts"
printf '../other:rw\n' > "$MOUNT_FILE"
out="$(AGENT_BOX_PROFILE=restricted launch opencode mounts 2>/dev/null)"
excludes "$out" "$TMP/other"

out="$(launch opencode mounts)"
contains "$out" "$TMP/other"
contains "$out" "Mounts file: $MOUNT_FILE"

# Credential stores and host config are refused, whatever the source.
mkdir -p "$TMP/home/.ssh" "$TMP/home/.config/autostart"
printf '%s\n' "$TMP/home/.ssh" "$TMP/home" > "$MOUNT_FILE"
out="$(HOME="$TMP/home" launch opencode mounts 2>/dev/null)"
excludes "$out" "$TMP/home"
printf '%s:rw\n' "$TMP/home/.config/autostart" > "$MOUNT_FILE"
if HOME="$TMP/home" launch opencode mounts >/dev/null 2>&1; then
  printf 'Writable mount of host config was allowed\n' >&2
  exit 1
fi
if HOME="$TMP/home" launch opencode --add-dir "$TMP/home/.ssh" mounts >/dev/null 2>&1; then
  printf -- '--add-dir of a credential store was allowed\n' >&2
  exit 1
fi
rm "$MOUNT_FILE"

# Git hooks and config stay read-only inside the box.
out="$(launch opencode mounts)"
contains "$out" "$TMP/project/.git/config (git, protected)"
out="$(AGENT_BOX_DRY_RUN=1 launch opencode)"
contains "$out" "$TMP/project/.git/config:$TMP/project/.git/config:ro"
out="$(AGENT_BOX_PROTECT_GIT=0 AGENT_BOX_DRY_RUN=1 launch opencode)"
excludes "$out" ".git/config:ro"

mkdir -p "$TMP/launcher-copy"
cp "$SCRIPT" "$TMP/launcher-copy/agent-box"
printf 'SENSITIVE_TEST_KEY=do-not-print-this-token\n' > "$TMP/launcher-copy/.env"
out="$(cd "$TMP/project" && AGENT_BOX_DRY_RUN=1 AGENT_BOX_NVIM=0 "$TMP/launcher-copy/agent-box" opencode)"
contains "$out" "-e SENSITIVE_TEST_KEY"
excludes "$out" "do-not-print-this-token"
out="$(cd "$TMP/project" && AGENT_BOX_DRY_RUN=1 AGENT_BOX_PROFILE=restricted "$TMP/launcher-copy/agent-box" opencode)"
excludes "$out" "SENSITIVE_TEST_KEY"

# Verify symlink launcher entrypoints resolve to the intended agents.
for name in claude opencode codex; do
  ln -sf "$SCRIPT" "$TMP/${name}-box"
  out="$(cd "$TMP/project" && env AGENT_BOX_DRY_RUN=1 AGENT_BOX_NVIM=0 AGENT_BOX_STATE_DIR="$TMP/state" "$TMP/${name}-box")"
  contains "$out" "$name "
done

# Antigravity uses the official binary and its own Google state mount.
out="$(AGENT_BOX_DRY_RUN=1 launch antigravity -p 'Explain this repo')"
contains "$out" "agy -p"
contains "$out" "$TMP/state/antigravity:/box"
contains "$out" "-e GEMINI_FORCE_FILE_STORAGE=true"
contains "$out" "box-antigravity.md:/box/.gemini/AGENTS.md:ro"
excludes "$out" "$TMP/state/claude:/box"
excludes "$out" "$TMP/state/codex:/box"

# Check all four symlink names, plus explicitly non-conflicting new Claude entrypoint.
for name in antigravity agent-claude; do
  ln -sf "$SCRIPT" "$TMP/${name}-box"
  out="$(cd "$TMP/project" && env AGENT_BOX_DRY_RUN=1 AGENT_BOX_NVIM=0 AGENT_BOX_STATE_DIR="$TMP/state" "$TMP/${name}-box")"
  if [[ "$name" == antigravity ]]; then
    contains "$out" "agy "
  else
    contains "$out" "claude "
  fi
done

# A named network is passed through; host and malformed names are refused.
out="$(AGENT_BOX_NETWORK=llm-net AGENT_BOX_DRY_RUN=1 launch opencode)"
contains "$out" "--network llm-net"
out="$(AGENT_BOX_NETWORK=llm-net launch opencode mounts)"
contains "$out" "limited to Docker network 'llm-net'"
for bad in host 'bad;name' container:abc; do
  if AGENT_BOX_NETWORK="$bad" AGENT_BOX_DRY_RUN=1 launch opencode >/dev/null 2>&1; then
    printf 'Expected AGENT_BOX_NETWORK=%s to be refused\n' "$bad" >&2
    exit 1
  fi
done

# --links-only installer must not replace a pre-existing legacy ~/bin/claude-box.
mkdir -p "$TMP/test-home/bin" "$TMP/installer"
printf '#!/bin/sh\necho original-claude-box\n' > "$TMP/test-home/bin/claude-box"
chmod +x "$TMP/test-home/bin/claude-box"
cp "$(dirname "$SCRIPT")"/{agent-box,install.sh,.env.example} "$TMP/installer/"
( cd "$TMP/installer" && HOME="$TMP/test-home" PATH="$TMP/test-home/bin:$PATH" bash ./install.sh --links-only ) >/dev/null
out="$("$TMP/test-home/bin/claude-box")"
contains "$out" "original-claude-box"
[[ "$(readlink -f "$TMP/test-home/bin/agent-claude-box")" == "$TMP/installer/agent-box" ]] || exit 1
[[ "$(readlink -f "$TMP/test-home/bin/antigravity-box")" == "$TMP/installer/agent-box" ]] || exit 1

printf 'All launcher tests passed.\n'
