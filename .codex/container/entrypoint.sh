#!/bin/sh
set -e

mkdir -p /home/codex/.agents/skills
chown codex:codex /home/codex/.codex /home/codex/.agents

exec setpriv --reuid=codex --regid=codex --init-groups \
  codex \
  --dangerously-bypass-approvals-and-sandbox \
  "$@"
