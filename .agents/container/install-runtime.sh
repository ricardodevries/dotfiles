#!/bin/sh
set -eu

apt-get update
apt-get install -y --no-install-recommends build-essential ca-certificates curl git jq openssh-client python3 zsh
rm -rf /var/lib/apt/lists/*
