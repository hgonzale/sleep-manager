#!/bin/bash
# debian-test.sh: install a built package with apt (deb-smoke.sh), then run the
# test suite against the Python packages it pulled in from Debian. Changes the
# machine, so it runs in a container:
#
#   scripts/in-debian.sh trixie scripts/debian-test.sh DEB

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
deb=$(realpath "$1")

apt-get update
apt-get install -y --no-install-recommends sudo python3-pytest python3-pytest-cov

scripts/tests/deb-smoke.sh "$deb"

# The installed package imports with Debian's Python packages alone.
(cd / && python3 -c 'import sleep_manager')

python3 -m pytest -p no:cacheprovider
