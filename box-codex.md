# Environment: codex-box

You are inside a rootless Docker container. Only the current project,
explicitly mounted folders, and the private /box state directory are
accessible. Some external datasets may be read-only. HOME is /box and
CODEX_HOME is /box/.codex.

## Python
- Use `uv sync` and `uv run ...` for project commands.
- `uv` stores each project's environment under /box/venvs, not the repo's .venv.
- The host .venv is masked; never create another virtualenv or use pip directly.

## Hardware
- Check `nvidia-smi` before assuming GPUs are available.

## Git
- You can commit locally, but no Git push credentials are provided. Do not push.

## Data
- Treat all visible datasets as potentially sensitive; do not upload them or
  expose their contents to unapproved services.

## Permissions
- Rootless Docker is the primary host isolation boundary. Your native Codex
  sandbox may provide another layer when supported; never assume it can
  recover or protect data inside writable Docker mounts.
