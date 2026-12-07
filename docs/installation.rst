Installation
============

Prerequisites
-------------

* Debian 12 (bookworm) or 13 (trixie), or another Linux distribution with systemd
* Python 3.11+
* Root/sudo access on both machines
* Wake-on-LAN capable NIC on the sleeper machine
* ``etherwake`` and ``ethtool`` installed

Debian Package Installation
---------------------------

Add the `honkeandpastrami apt repository <https://github.com/honkeandpastrami/debian-repo>`_ and install; ``apt upgrade`` picks up new releases:

.. code-block:: bash

   sudo curl -fsSLo /etc/apt/keyrings/honkeandpastrami.pgp https://honkeandpastrami.github.io/debian-repo/honkeandpastrami.pgp
   printf 'Types: deb\nURIs: https://honkeandpastrami.github.io/debian-repo\nSuites: stable\nComponents: main\nSigned-By: /etc/apt/keyrings/honkeandpastrami.pgp\n' \
     | sudo tee /etc/apt/sources.list.d/honkeandpastrami.sources
   sudo apt update && sudo apt install sleep-manager

The package's Python dependencies (``python3-flask``, ``python3-requests``,
``gunicorn``) come from Debian; installing it downloads nothing from PyPI.

Edit the config file (see :doc:`configuration` for all options):

.. code-block:: bash

   sudo nano /etc/sleep-manager/sleep-manager-config.toml

Start and enable the service:

.. code-block:: bash

   sudo systemctl start sleep-manager
   sudo systemctl enable sleep-manager

Manual Installation
-------------------

Without the Debian package, install with `uv <https://docs.astral.sh/uv/>`_
into a virtual environment; uv fetches the Python dependencies from PyPI.

Install system dependencies:

.. code-block:: bash

   sudo apt update
   sudo apt install etherwake ethtool

Create the application user and directory:

.. code-block:: bash

   sudo mkdir -p /usr/lib/sleep-manager
   sudo useradd --system --user-group --shell /bin/false sleep-manager

Create a virtual environment and install from a checkout of this repository:

.. code-block:: bash

   sudo uv venv /usr/lib/sleep-manager/venv
   sudo uv pip install --python /usr/lib/sleep-manager/venv .

Install systemd services:

.. code-block:: bash

   sudo cp systemd/sleep-manager.service /etc/systemd/system/
   sudo cp systemd/sleep-manager-delay.service /etc/systemd/system/

The unit runs Debian's ``/usr/bin/gunicorn``; point it at the venv's instead
with a drop-in, ``/etc/systemd/system/sleep-manager.service.d/venv.conf``:

.. code-block:: ini

   [Service]
   ExecStart=
   ExecStart=/usr/lib/sleep-manager/venv/bin/gunicorn \
       --bind unix:/run/sleep-manager/sleep-manager.sock \
       --workers 1 \
       --timeout 30 \
       "sleep_manager:create_app()"

Then enable it:

.. code-block:: bash

   sudo systemctl daemon-reload
   sudo systemctl enable sleep-manager

Then create and edit the config file as above. See :doc:`configuration` for all options.

Wake-on-LAN setup (sleeper)
---------------------------

1. Enter BIOS/UEFI during boot (often F2, F10, or Del).
2. Enable Wake-on-LAN (may be labeled "Power on by PCI-E").
3. Save and reboot.

Enable WoL on the NIC via NetworkManager:

.. code-block:: bash

   nmcli connection modify <connection-name> 802-3-ethernet.wake-on-lan magic

Or manually with ethtool:

.. code-block:: bash

   sudo ethtool -s <iface> wol g

Packaging (Build the .deb)
--------------------------

The release package is built on Debian 12 and installs on Debian 12 and 13.
With docker, build it in a clean Debian 12 container, then install it and run
the test suite against Debian's packages on each release:

.. code-block:: bash

   deb=$(scripts/in-debian.sh bookworm scripts/debian-build.sh)
   scripts/in-debian.sh bookworm scripts/debian-test.sh "$deb"
   scripts/in-debian.sh trixie scripts/debian-test.sh "$deb"

``debian-test.sh`` changes the container it runs in (it installs packages and
writes ``/etc``), so run it only through ``in-debian.sh``.

To build directly on a Debian machine, install the build dependencies from
``debian/control`` and build:

.. code-block:: bash

   sudo apt update
   sudo apt build-dep ./
   ./scripts/build-deb.sh

For operations and troubleshooting, see :doc:`operations` and :doc:`troubleshooting`.
