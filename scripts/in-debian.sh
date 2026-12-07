#!/bin/bash
# in-debian.sh: run a command in a fresh Debian container, with this checkout
# mounted at /src as its working directory. Needs docker.
#
#   scripts/in-debian.sh RELEASE COMMAND [ARG...]    (RELEASE: bookworm, trixie)

set -euo pipefail

release=$1
shift

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

exec docker run --rm -e DEBIAN_FRONTEND=noninteractive \
    -v "$PROJECT_DIR:/src" -w /src "debian:$release" "$@"
