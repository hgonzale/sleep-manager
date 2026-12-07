#!/usr/bin/env bash
# deb-smoke.sh: install a built package on this machine and check what its
# postinst does: the JSON and TOML config migrations, and the Homebridge plugin
# install through npm under /opt/homebridge. Changes the machine (packages,
# /etc/sleep-manager, /opt/homebridge), so it runs on a CI runner.
#
#   scripts/tests/deb-smoke.sh DEB

set -euo pipefail

deb=$(realpath "$1")

assert_config() {
    local label="$1"
    if ! sudo test -f /etc/sleep-manager/sleep-manager-config.toml; then
        echo "Missing /etc/sleep-manager/sleep-manager-config.toml ($label)"
        exit 1
    fi
    if ! sudo grep -q '^\[common\]' /etc/sleep-manager/sleep-manager-config.toml; then
        echo "Missing [common] section ($label)"
        sudo cat /etc/sleep-manager/sleep-manager-config.toml
        exit 1
    fi
    if ! sudo grep -q '^api_key = "secret"$' /etc/sleep-manager/sleep-manager-config.toml; then
        echo "Missing api_key entry ($label)"
        sudo cat /etc/sleep-manager/sleep-manager-config.toml
        exit 1
    fi
}

# The JSON config migration.
sudo mkdir -p /etc/sleep-manager
cat << 'EOF' | sudo tee /etc/sleep-manager/sleep-manager-config.json > /dev/null
{
  "DOMAIN": "localdomain",
  "PORT": 51339,
  "DEFAULT_REQUEST_TIMEOUT": 4,
  "API_KEY": "secret",
  "ROLE": "waker",
  "WAKER": {"name": "waker", "wol_exec": "/usr/sbin/etherwake"},
  "SLEEPER": {"name": "sleeper", "mac_address": "aa:bb:cc"}
}
EOF
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "$deb"
assert_config "json migration"

# The TOML config migration.
sudo rm -f /etc/sleep-manager/sleep-manager-config.json
cat << 'EOF' | sudo tee /etc/sleep-manager/sleep-manager-config.toml > /dev/null
[COMMON]
ROLE = "waker"
DOMAIN = "localdomain"
PORT = 51339
DEFAULT_REQUEST_TIMEOUT = 4
API_KEY = "secret"

[WAKER]
name = "waker"
wol_exec = "/usr/sbin/etherwake"

[SLEEPER]
name = "sleeper"
mac_address = "aa:bb:cc"
EOF
sudo UCF_FORCE_CONFFNEW=1 DEBIAN_FRONTEND=noninteractive apt-get install -y --reinstall "$deb"
assert_config "toml migration"

# The Homebridge npm path: node and npm under /opt/homebridge, not in PATH.
sudo mkdir -p /opt/homebridge/bin
sudo tee /opt/homebridge/bin/homebridge > /dev/null << 'SH'
#!/bin/sh
exit 0
SH
sudo tee /opt/homebridge/bin/node > /dev/null << 'SH'
#!/bin/sh
exec "$@"
SH
sudo tee /opt/homebridge/bin/npm > /dev/null << 'SH'
#!/bin/sh
echo "npm $*" >> /tmp/npm-calls.log
exit 0
SH
sudo chmod +x /opt/homebridge/bin/homebridge /opt/homebridge/bin/node /opt/homebridge/bin/npm
# Reinstall: postinst should now find /opt/homebridge/bin/npm.
sudo UCF_FORCE_CONFFNEW=1 DEBIAN_FRONTEND=noninteractive apt-get install -y --reinstall "$deb"
if ! grep -q 'npm install --prefix.*/homebridge-sleep-manager' /tmp/npm-calls.log 2> /dev/null; then
    echo "ERROR: expected npm install --prefix call not found in /tmp/npm-calls.log"
    cat /tmp/npm-calls.log || echo "(log missing)"
    exit 1
fi
echo "OK: npm was called: $(cat /tmp/npm-calls.log)"
echo "deb-smoke: ok"
