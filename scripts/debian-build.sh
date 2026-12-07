#!/bin/bash
# debian-build.sh: install the build dependencies from debian/control and build
# the package. Prints the package's path, as build-deb.sh does. Installs
# packages, so it runs in a container:
#
#   scripts/in-debian.sh bookworm scripts/debian-build.sh

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

{
    apt-get update
    apt-get install -y --no-install-recommends git
    apt-get build-dep -y ./
} >&2

# The checkout belongs to another user than the container's root.
git config --global --add safe.directory "$PWD"

scripts/build-deb.sh
