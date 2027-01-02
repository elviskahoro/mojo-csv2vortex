#!/usr/bin/env bash
# uv + rustup (no default toolchain; build_quixote_vortex pins Rust 1.99.1).
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/ci_cd_root.sh"

mkdir -p "${HOME}/.local/bin"
case "$(uname -s)" in
Darwin)
	case "$(uname -m)" in
	arm64)
		ua=aarch64-apple-darwin
		uh=9f29a3f22aff771cb5695eb5e3f77e359177e6d09ea0278b0aa3928ec6b63fb1
		;;
	*)
		echo "unsupported arch" >&2
		exit 1
		;;
	esac
	curl -fsSL --retry 3 -o /tmp/uv.tgz "https://github.com/astral-sh/uv/releases/download/0.14.0/uv-${ua}.tar.gz"
	echo "${uh}  /tmp/uv.tgz" | shasum -a 256 -c -
	tar xzf /tmp/uv.tgz -C "${HOME}/.local/bin" --strip-components=1 "uv-${ua}/uv"
	curl -fsSL --retry 3 -o /tmp/rustup-init "https://static.rust-lang.org/rustup/dist/${ua}/rustup-init"
	curl -fsSL --retry 3 -o /tmp/rustup-init.sha256 "https://static.rust-lang.org/rustup/dist/${ua}/rustup-init.sha256"
	(cd /tmp && shasum -a 256 -c rustup-init.sha256)
	;;
Linux)
	case "$(uname -m)" in
	x86_64)
		ua=x86_64-unknown-linux-gnu
		uh=5ef099434875a9c9178db4c6d058b829f9b0619aaf9258ee38dec848acc216b9
		;;
	*)
		echo "heavy-tools: linux $(uname -m) not supported for round-trip" >&2
		exit 1
		;;
	esac
	curl -fsSL --retry 3 -o /tmp/uv.tgz "https://github.com/astral-sh/uv/releases/download/0.14.0/uv-${ua}.tar.gz"
	echo "${uh}  /tmp/uv.tgz" | sha256sum -c -
	tar xzf /tmp/uv.tgz -C "${HOME}/.local/bin" --strip-components=1 "uv-${ua}/uv"
	curl -fsSL --retry 3 -o /tmp/rustup-init "https://static.rust-lang.org/rustup/dist/${ua}/rustup-init"
	curl -fsSL --retry 3 -o /tmp/rustup-init.sha256 "https://static.rust-lang.org/rustup/dist/${ua}/rustup-init.sha256"
	(cd /tmp && sha256sum -c rustup-init.sha256)
	;;
*)
	echo "unsupported OS" >&2
	exit 1
	;;
esac

chmod +x /tmp/rustup-init
/tmp/rustup-init -y --profile minimal --default-toolchain none --no-modify-path

export PATH="${HOME}/.pixi/bin:${HOME}/.local/bin:${HOME}/.cargo/bin:${PATH}"
uv --version
