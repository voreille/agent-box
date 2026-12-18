# agent-box

Run **Claude Code**, **OpenCode**, **OpenAI Codex CLI**, and **Google Antigravity CLI** inside the same
project-scoped, **rootless Docker** development environment. The four agents have separate logins, sessions,
virtual environments and caches. This project adapts the workflow of
[voreille/claude-box](https://github.com/voreille/claude-box) with deliberately
safer mount defaults.

The goal is to limit what an agent can do to the **host**. It is not a security
boundary against sending visible source code or secrets to a model provider.

## Quick start

You need Linux, Docker with a working **rootless** context, Git and Bash.
Rootless installation (if not already configured):

```bash
dockerd-rootless-setuptool.sh install --force
systemctl --user enable --now docker
docker --context rootless info | grep -i rootless
```

From this directory:

```bash
./install.sh
cd ~/workspaces/my-project
agent-claude-box                   # Claude Code (new agent-box; legacy claude-box stays untouched)
opencode-box                       # OpenCode TUI
codex-box                          # OpenAI Codex CLI (ChatGPT login supported)
antigravity-box                    # Google Antigravity CLI (Google sign-in)
opencode-box auth login anthropic  # first-time provider setup, if needed
```

If `~/bin` is not in your `PATH`, add it in your shell setup. The installer
builds one image containing all four CLIs and installs `agent-claude-box`,
`opencode-box`, `codex-box`, `antigravity-box`, and `agent-box`. It installs
`claude-box` **only if that command does not already exist**, to preserve an
older launcher. Existing launcher files are not overwritten.

To connect OpenCode to a provider, use `/connect` in the TUI, or
`opencode-box auth login`. Using Claude models through OpenCode normally
requires Anthropic API access, not just a Claude Code subscription.

### Codex login inside Docker

Use the official OpenAI Codex CLI with your ChatGPT subscription (subject to
plan limits), or choose API-key authentication if you prefer API billing:

```bash
cd ~/workspaces/my-project
codex-box login --device-auth  # best for Docker/SSH; enable device login in ChatGPT settings
codex-box                       # interactive TUI
codex-box login status
codex-box exec "Explain this codebase" # noninteractive agent task
```

Codex credentials and sessions persist under
`~/.agent-box/codex/.codex/` (inside the container as `/box/.codex/`).
This is **not** the host's `~/.codex`, nor OpenCode's credential store.
Device-code sign-in is a beta feature and may need to be enabled for your
ChatGPT account. If unavailable, follow the official browser/SSH-forwarded
login instructions. Do not put `auth.json` in your repository.

Codex normally applies a second, **native sandbox** inside the container.
On some Docker installations that sandbox can fail because Landlock or seccomp
features are unavailable. Only in that case, you can run
`codex-box --sandbox danger-full-access`. This disables the *inner Codex*
sandbox; it does **not** disable the Docker sandbox. It does, however, allow
Codex to modify anything writable inside the container, including files in
`/box`. Prefer keeping Codex's native sandbox when it works.

## Antigravity (Google) login inside Docker

The official Google Antigravity CLI is named `agy`. The image installs it from
[Google's Linux installer](https://antigravity.google/download). Launch it via:

```bash
cd ~/workspaces/my-project
antigravity-box                     # sign in with your Google account
antigravity-box -p "Explain this repo"  # one-off prompt
antigravity-box mounts              # inspect host filesystem exposure
```

Sign in interactively on first launch. For Docker/SSH, you may need to copy
an OAuth URL into a browser and paste an authorization code. The Google
account's Free, Pro or Ultra usage allowances apply; no Gemini API key is
required for this sign-in option. Its settings and sessions live under
`~/.agent-box/antigravity/.gemini/` and are visible in the container as
`/box/.gemini/`, independent of any host Gemini CLI or Antigravity installation.
Global instructions are provided as `/box/.gemini/AGENTS.md`.

**Credential caveat:** Antigravity normally prefers an OS keyring, which
headless Docker containers often lack. The launcher sets
`GEMINI_FORCE_FILE_STORAGE=true` to request persistent file-backed OAuth
storage inside the private agent-state mount. This is **less secure** than an
OS keyring (tokens can be readable to processes inside that agent container).
A known Antigravity Linux-container OAuth persistence issue has affected some
CLI versions, so an actual sign-in/resume test is still necessary. If Google
OAuth cannot persist, consider their supported Gemini API-key authentication
or using a host keyring/SSH-native setup instead. Never put tokens in the repo.

For API-key access, explicitly configure `modelProvider: "gemini"` in
`~/.agent-box/antigravity/.gemini/antigravity-cli/settings.json` and forward
`GEMINI_API_KEY` via the `.env` file using a **bare variable name**. Google
notes that just setting the key without `modelProvider` has no effect.

## Preserving your existing `claude-box` sessions

**The previous archive's installer could overwrite `~/bin/claude-box`. This
release deliberately avoids that.** Your old `claude-box` command is left
alone if it already exists. Use `agent-claude-box` or `agent-box claude` for
the new multi-agent implementation. Both launch the same Claude CLI, but this
new runner's state is **separate** (`~/.agent-box/claude`), including history
and login, unless you deliberately configure overlapping paths.

- Old sessions remain where your original launcher stored them; no migration,
  deletion, or modification is attempted here.
- A new Claude login might be required. The new launcher will **not** list
  old conversations in `--resume`/`--continue` by default.
- If the original `claude-box` was already replaced by the previous archive,
  you may need to restore the original symlink or script from your old repo.
  This installer does not recover an overwritten command automatically.
- Git workspace files remain shared if you invoke both launchers in the same
  repository. Do not let both write to the same files concurrently.

To check what each name resolves to:

```bash
command -v claude-box
readlink -f "$(command -v claude-box)"
command -v agent-claude-box
readlink -f "$(command -v agent-claude-box)"
```

## Usage

```bash
cd ~/workspaces/my-project
agent-claude-box --continue
opencode-box --continue
codex-box resume                     # resume a prior Codex session
antigravity-box                       # interactive Antigravity session
antigravity-box -p "Explain this function"
opencode-box shell                   # shell with the same mounts/state
opencode-box mounts                  # inspect mounts without starting Docker
codex-box mounts                     # same check for Codex mounts
opencode-box --add-dir ../other-repo # extra writable repo (normal mode only)
AGENT_BOX_PROFILE=restricted opencode-box
AGENT_BOX_DRY_RUN=1 opencode-box     # show command, don't run it
AGENT_BOX_GPUS=all agent-claude-box # if NVIDIA rootless runtime is configured
```

`--add-dir` is supported by all four **launchers**, but only passed as a CLI flag
to Claude Code. OpenCode, Codex and Antigravity can use the extra mounted path by its absolute name;
Antigravity also supports `/add-dir` inside its TUI.
Repeat `--add-dir PATH` for multiple directories.
The original host paths are preserved inside the container, including the
working subdirectory and relative symlinks.

### Default access

| Host location | Access |
|---|---|
| Current Git repository | Read/write |
| `~/.agent-box/claude` | Read/write, visible as `/box` to **new** Claude launcher only |
| `~/.agent-box/opencode` | Read/write, visible as `/box` to OpenCode |
| `~/.agent-box/codex` | Read/write, visible as `/box` to Codex |
| `~/.agent-box/antigravity` | Read/write, visible as `/box` to Antigravity |
| Repo `.venv` | Masked with empty tmpfs (host `.venv` is untouched) |
| Repo `.git/hooks`, `.git/config` | Read-only (`AGENT_BOX_PROTECT_GIT=0` to allow writes) |
| Entries in the project's mounts file |  Read-only, unless `:rw` in normal mode |
| Extra directories, auto-discovered symlinks | **Not accessible by default** |
| Host home, SSH keys, Git credentials, Docker socket | Not mounted |

`uv` is a wrapper: `uv run ...` creates project-specific environments under
`/box/venvs/<project>-<hash>` rather than trying to reuse the host `.venv`.
This follows the original `claude-box` approach.

## Additional data directories

To make data available in one project, list it in that project's mounts file.
It lives in the agent state, **outside the project**, so an agent cannot edit
it to widen its own access at the next launch. Run `<launcher> mounts` in the
project to print its path, e.g. `~/.agent-box/mounts/my-project-1a2b3c4d.mounts`.
One path per line; paths are relative to the Git root unless absolute:

```text
../another-project               # read-only
/mnt/nas6/scorpion:ro            # read-only data
../related-project:rw            # writable (normal profile only)
```

A `.agent-box.mounts` or `.claude-box.mounts` file inside the project is
ignored with a warning: review it, then copy it to the path above. Check effective
permissions using `agent-claude-box mounts`, `opencode-box mounts`, `codex-box mounts`,
or `antigravity-box mounts`.

For common paths, edit `.env` next to the launcher:

```dotenv
AGENT_BOX_RO=/mnt/nas6/reference:/mnt/nas7/shared
AGENT_BOX_RW=~/.cache/huggingface
HF_HOME=~/.cache/huggingface
```

**Read-only still means readable.** Do not mount confidential data or token
stores if the model provider is not authorized to receive that information.
The Hugging Face cache can contain an authentication token.

Whatever the source (mounts file, `.env`, `--add-dir`, symlinks), the launcher
refuses credential stores such as `~/.ssh`, `~/.gnupg`, `~/.aws`, `~/.kube`,
`~/.docker`, `~/.config/gh` and `~/.git-credentials`, and any folder that
contains one. Extra **writable** mounts are also refused for host config and
startup paths (`~/.config`, `~/.local`, `~/bin`, shell rc files, `/etc`, `/usr`,
the agent state and the launcher folder), since writes there would run on the host.

### Automatic symlinks: opt-in with an allowlist

Unlike the original `claude-box`, external symlinks are **not** mounted
automatically. To enable them only for known dataset roots:

```dotenv
AGENT_BOX_AUTO_MOUNTS=1
AGENT_BOX_AUTO_MOUNT_ROOTS=/mnt/nas6:/mnt/nas7
```

Symlink targets outside those roots are skipped with a warning. If a symlink
targets an individual file, only that **file** is mounted read-only, not its
entire parent directory. You can always use the mounts file for explicit
paths instead.

## Normal and restricted profiles

Both profiles retain rootless Docker, `no-new-privileges`, dropped Linux
capabilities, a PID limit and a private agent home.

| Behavior | `normal` (default) | `restricted` |
|---|---|---|
| Current project RW | Yes | Yes |
| Extra CLI `--add-dir` | Yes | Rejected |
| Mounts file, `AGENT_BOX_RO/RW` | Yes | Ignored |
| Automatic allowlisted symlink mounts | Optional | Disabled |
| Host Neovim config/plugins | Optional, RO | Disabled |
| Extra forwarded environment variables | Explicit opt-in | Disabled |
| Provider credentials inside `/box` | Yes | Yes |
| Internet | Yes by default | Yes by default |

`restricted` primarily narrows the **filesystem and environment**. It is **not
an anti-exfiltration mode**: an agent can still read the project and its saved
provider credentials, and it still needs internet for remote LLMs. For fully
offline use, set `AGENT_BOX_NETWORK=none`, but remote model APIs won't work.
To use a local model server without internet, put the server on an internal
Docker network (`internal: true` in Compose) and set `AGENT_BOX_NETWORK` to that
network's name: the agent then reaches only containers on it. The launcher
checks that the network exists and warns if it is not internal.
To limit an online agent to approved destinations, you need a separate network
egress policy/proxy rather than just Docker's default network.

Use `AGENT_BOX_PIDS_LIMIT=256` (default) and optional `AGENT_BOX_MEMORY=16g`
for resource caps. Limits may require cgroup v2 delegation in rootless Docker.

## Environment and secrets

`./install.sh` copies `.env.example` to `.env` (gitignored). The launcher
**parses** the file; it never executes it. Any non-`AGENT_BOX_` `KEY=value`
line is an explicit environment variable forwarded to the container in normal
mode. A line containing only `KEY` forwards an existing host environment
variable, which is preferable for API keys:

```dotenv
ANTHROPIC_API_KEY
# rather than putting ANTHROPIC_API_KEY=secret in the file
```

The Docker command only includes the **names** of forwarded variables, not
their values. `HOME`, `PATH`, `XDG_*` and `DOCKER_*` cannot be overridden from
`.env`. For routine login, prefer OpenCode's `/connect` and Claude's browser
login; their credentials persist separately under `~/.agent-box/`.

Agent state directories are created with permissions `0700`, but the active
agent can read its own credentials. Host `~/.gitconfig` is not mounted. The
launcher forwards only Git author and committer name/email, if configured
(`AGENT_BOX_GIT_IDENTITY=0` disables this).
It does not provide SSH keys or Git authentication, so push from the host.

## Instructions and editor

The `box-claude.md` file is exposed as `/box/.claude/CLAUDE.md`,
`box-opencode.md` as `/box/.config/opencode/AGENTS.md`, `box-codex.md`
as `/box/.codex/AGENTS.md`, and `box-antigravity.md` as
`/box/.gemini/AGENTS.md`, all read-only.
Edit them in this repository to update the global agent guidance.

Normal mode can mount your host Neovim config/plugins read-only via
`AGENT_BOX_NVIM=1` (default). Restricted mode never mounts them.

## Updating

If working from a cloned Git repository, pull updates before rebuilding. If
working from a downloaded archive, extract the new release over your existing
project directory (preserving your private `.env`) and run:

```bash
./install.sh --no-cache
```

Dockerfile changes and CLI upgrades require an image rebuild. Launcher,
instructions and `.env` changes apply at the next session.
`./install.sh --links-only` installs only symlinks and the local `.env`, with
no Docker required. It does not replace existing commands.

## Security boundaries and limitations

- **Always inspect `mounts`** when changing data mounts. The current project
  (including `.git`) is intentionally writable and can be deleted or modified.
  `.git/hooks` and `.git/config` are read-only in the box, because they would run
  on the host at your next `git` command; so `git remote add` and other config
  changes fail inside the box. Submodule configs under `.git/modules` are not
  covered. Review unexpected changes to other files, such as a `Makefile` or
  `.envrc`, before running them on the host.
- This tool explicitly **refuses rootful Docker daemons**. It also refuses
  mounting `/`, your home directory, or its parent as an entire host mount.
- No container is an absolute kernel-level security boundary; update your host
  kernel and Docker regularly.
- Outbound internet is unrestricted unless you configure a separate policy.
- Antigravity file-backed OAuth tokens persist on the host in its *own* box state
  and should be treated as sensitive credentials. Persistent OAuth in headless
  Linux may be version-dependent.
- Tool prompts and external model requests can disclose visible files.
- `--network none` blocks remote LLM APIs; it is useful only with an entirely
  local/in-container workflow, or use a named internal network shared with a
  local model server (`AGENT_BOX_NETWORK=<name>`).
- For genuinely untrusted code, high-value credentials, or sensitive patient
  data, prefer a separate VM/account plus an approved model endpoint and a
  network egress policy.

## Quick validation

Run the local shell tests without a Docker daemon:

```bash
./tests/test_launcher.sh
```

They cover the profiles, symlink allowlist, mount masking, per-agent state,
Antigravity CLI dispatch, argument forwarding, and non-overwriting installation
of `claude-box`. A real `docker build` and first-time provider login still
need to be run on the target machine.
