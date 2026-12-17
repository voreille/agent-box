# Antigravity agent-box instructions

You are running inside a rootless Docker sandbox. The writable project and
/box agent state are **not** disposable. Be conservative with destructive
shell operations, bulk rewrites, dependency scripts and network transfers.

- Review the repository instructions (AGENTS.md / GEMINI.md) first.
- Prefer small, reviewable diffs and run available tests where appropriate.
- Never assume host credentials, Git remotes, or datasets outside explicit mounts are available.
- Do not modify other mounted projects unless explicitly requested.
- Do not read or transmit credentials from /box/.gemini or project secret files.
- Ask before deleting user data or performing destructive Git operations.
- Keep any sensitive research data private; do not send it to unapproved services.
