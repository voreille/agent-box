#!/bin/sh
# Keep container virtual environments separate from host .venvs.
# Each agent has its own persistent /box/venvs and /box/.cache/uv.
if [ -z "${UV_PROJECT_ENVIRONMENT:-}" ]; then
  root=$(git rev-parse --show-toplevel 2>/dev/null)
  if [ -z "$root" ]; then
    dir=$(pwd -P)
    while [ "$dir" != "/" ] && [ ! -f "$dir/pyproject.toml" ]; do dir=$(dirname "$dir"); done
    if [ -f "$dir/pyproject.toml" ]; then root=$dir; else root=$(pwd -P); fi
  fi
  hash=$(printf '%s' "$root" | sha1sum | cut -c1-8)
  UV_PROJECT_ENVIRONMENT="$HOME/venvs/$(basename "$root")-$hash"
  export UV_PROJECT_ENVIRONMENT
fi
exec /usr/local/lib/uv/uv "$@"
