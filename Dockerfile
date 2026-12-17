# Shared development image for Claude Code, OpenCode, Codex CLI, and Google Antigravity CLI. Runtime authorization stays in /box;
# no logins or project files are baked into the image.
FROM python:3.12-slim

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      bash ca-certificates curl git ripgrep procps less build-essential \
 && rm -rf /var/lib/apt/lists/*

COPY --from=ghcr.io/astral-sh/uv:latest /uv /usr/local/lib/uv/uv
COPY --from=ghcr.io/astral-sh/uv:latest /uvx /usr/local/lib/uv/uvx
COPY uv-shim.sh /usr/local/bin/uv
RUN chmod 755 /usr/local/bin/uv \
 && ln -s /usr/local/lib/uv/uvx /usr/local/bin/uvx

# Claude Code native installer; copy the executable to a HOME-independent path.
RUN curl -fsSL https://claude.ai/install.sh | bash \
 && cp -L /root/.local/bin/claude /usr/local/bin/claude \
 && rm -rf /root/.local /root/.claude /root/.claude.json
ENV DISABLE_AUTOUPDATER=1

# OpenCode v2 native CLI (installer places it under ~/.opencode/bin).
RUN curl -fsSL https://opencode.ai/v2/install | bash \
 && cp -L /root/.opencode/bin/opencode /usr/local/bin/opencode \
 && rm -rf /root/.opencode

# Official OpenAI Codex CLI. Node comes from the official image rather than
# installing an unrelated system npm package. Keep node available for projects.
COPY --from=node:22-bookworm-slim /usr/local/bin/node /usr/local/bin/node
COPY --from=node:22-bookworm-slim /usr/local/lib/node_modules /usr/local/lib/node_modules
RUN ln -s /usr/local/lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
 && ln -s /usr/local/lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx \
 && npm install --global @openai/codex@latest \
 && npm cache clean --force

# Google Antigravity's official Linux CLI, installed straight into a global
# path with --dir. The installer stages under /root/.cache and runs
# `agy install`, which may write to /root; clear that build home afterwards
# (the container runs with HOME=/box).
RUN curl -fsSL https://antigravity.google/cli/install.sh -o /tmp/agy-install.sh \
 && bash /tmp/agy-install.sh --dir /usr/local/bin \
 && test -x /usr/local/bin/agy \
 && rm -f /tmp/agy-install.sh \
 && rm -rf /root/.gemini /root/.cache/antigravity /root/.local /root/.antigravity
ENV AGY_CLI_DISABLE_AUTO_UPDATE=true

# Neovim for editing prompts in the container. Optional host config is mounted
# read-only by the launcher in normal mode.
RUN arch="$(uname -m | sed 's/aarch64/arm64/')" \
 && curl -fsSL "https://github.com/neovim/neovim/releases/download/stable/nvim-linux-${arch}.tar.gz" \
    | tar -xz -C /opt \
 && ln -s "/opt/nvim-linux-${arch}/bin/nvim" /usr/local/bin/nvim
ENV EDITOR=nvim VISUAL=nvim

WORKDIR /box
