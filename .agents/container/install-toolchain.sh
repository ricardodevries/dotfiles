#!/bin/sh
set -eu

agent="$1"
useradd -m -u 1000 -s "$SHELL" "$agent"
install -d -o "$agent" -g "$agent" "$HOME/.$agent" "$HOME/.agents" "$HOME/.agents/skills"

versions="$(/usr/bin/python3 - <<'PY'
import re
import tomllib

with open("/tmp/toolchain.toml", "rb") as file:
    config = tomllib.load(file)

if config.keys() != {"rust", "python"}:
    raise SystemExit("toolchain.toml must contain rust and python versions.")

for tool, version in config.items():
    if not isinstance(version, str) or not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
        raise SystemExit(f'Set {tool} to a quoted major.minor.patch version in toolchain.toml.')

print(config["rust"], config["python"])
PY
)"
rust_version="${versions% *}"
python_version="${versions#* }"

as_agent() {
	setpriv --reuid="$agent" --regid="$agent" --init-groups "$@"
}

curl -fsSL https://sh.rustup.rs -o /tmp/rustup-init.sh
as_agent sh /tmp/rustup-init.sh -y \
	--profile minimal \
	--default-toolchain "$rust_version" \
	--component clippy,rustfmt,rust-src \
	--no-modify-path
rm /tmp/rustup-init.sh

curl -fsSL https://astral.sh/uv/install.sh -o /tmp/uv-install.sh
as_agent env UV_UNMANAGED_INSTALL="$HOME/.local/bin" sh /tmp/uv-install.sh
rm /tmp/uv-install.sh
as_agent "$HOME/.local/bin/uv" --no-cache python install --default "$python_version"
