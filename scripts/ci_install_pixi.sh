#!/usr/bin/env bash
# Install pinned pixi on Linux or macOS and prepend to PATH.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/ci_cd_root.sh"

mkdir -p "${HOME}/.pixi/bin"
case "$(uname -s)" in
Darwin)
	curl -fsSL --retry 3 -o /tmp/pixi.tgz \
		"https://github.com/prefix-dev/pixi/releases/download/v0.84.2/pixi-aarch64-apple-darwin.tar.gz"
	echo "039d4b48c7e17bc62a36faa2af1b13d0d187f5dd6e8fea17e0587302438df6e6  /tmp/pixi.tgz" | shasum -a 256 -c -
	tar xzf /tmp/pixi.tgz -C "${HOME}/.pixi/bin" pixi
	;;
Linux)
	case "$(uname -m)" in
	x86_64)
		pa=x86_64
		ph=6d2a576bde0a7b26533a068fec0aea6e4ee21c36668efc1dc73fce90110906ae
		;;
	aarch64)
		pa=aarch64
		ph=0957b6352d077bb3ffcce913f90b1e6cfbc6b98888a45d59ee2910e8c4811110
		;;
	*)
		echo "unsupported arch $(uname -m)" >&2
		exit 1
		;;
	esac
	curl -fsSL --retry 3 -o /tmp/pixi.tgz \
		"https://github.com/prefix-dev/pixi/releases/download/v0.84.2/pixi-${pa}-unknown-linux-musl.tar.gz"
	echo "${ph}  /tmp/pixi.tgz" | sha256sum -c -
	tar xzf /tmp/pixi.tgz -C "${HOME}/.pixi/bin" pixi
	;;
*)
	echo "unsupported OS $(uname -s)" >&2
	exit 1
	;;
esac
export PATH="${HOME}/.pixi/bin:${PATH}"
pixi --version
