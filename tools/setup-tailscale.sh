#!/bin/bash
# Install Tailscale on a pdx203 Ubuntu Touch device from a PC, over SSH.
# The rootfs is tiny and read-only-ish, so the static binaries live in
# /home/phablet/.local/tailscale and only the systemd unit goes in /etc.
#
#   tools/setup-tailscale.sh [ssh-host] [tailscale-version]
#   e.g. tools/setup-tailscale.sh phablet@10.15.19.82
#
# Afterwards, open the login URL it prints, then connect with
#   ssh phablet@<device-hostname-or-100.x-address>
# Nothing about your tailnet is stored in this repository.
set -euo pipefail
HOST=${1:-phablet@10.15.19.82}
VER=${2:-1.106.3}
TGZ=tailscale_${VER}_arm64.tgz
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT

echo ">> downloading $TGZ"
curl -fL --progress-bar -o "$TMP/$TGZ" "https://pkgs.tailscale.com/stable/$TGZ"
tar -C "$TMP" -xzf "$TMP/$TGZ"
D="$TMP/tailscale_${VER}_arm64"

echo ">> copying binaries to $HOST"
ssh "$HOST" 'mkdir -p ~/.local/tailscale/state'
scp -q "$D/tailscale" "$D/tailscaled" "$HOST:.local/tailscale/"

echo ">> installing systemd unit (sudo password will be asked)"
ssh -t "$HOST" 'sudo sh -e -c "
cat > /etc/systemd/system/tailscaled.service <<UNIT
[Unit]
Description=Tailscale node agent
After=network-online.target
Wants=network-online.target

[Service]
ExecStart=/home/phablet/.local/tailscale/tailscaled --state=/home/phablet/.local/tailscale/state/tailscaled.state --socket=/run/tailscale/tailscaled.sock
RuntimeDirectory=tailscale
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable --now tailscaled
systemctl enable --now ssh
sleep 2
/home/phablet/.local/tailscale/tailscale --socket=/run/tailscale/tailscaled.sock up --ssh=false
"'
echo ">> done. Check status with:"
echo "   ssh $HOST ~/.local/tailscale/tailscale --socket=/run/tailscale/tailscaled.sock status"
