#!/bin/bash
# Change the RustDesk hbbs (ID server) and hbbr (relay) listening ports.
# Usage: sudo ./change-ports.sh <ID_PORT> <RELAY_PORT>
# Example: sudo ./change-ports.sh 8080 8443
#
# hbbs listens on the given port minus 1 (NAT test), the given port
# (rendezvous) and the given port plus 2 (websocket). hbbr listens on the
# given port (relay) and the given port plus 2 (websocket). The Key is
# untouched. The client ID server and relay server ports must be updated
# to match after this runs.
set -euo pipefail

[ "$(id -u)" = 0 ] || { echo "Run this script as root." >&2; exit 1; }
[ $# -eq 2 ] || { echo "Usage: $0 <ID_PORT> <RELAY_PORT>" >&2; exit 1; }

ID_PORT="$1"
RELAY_PORT="$2"
HBBS_WS_PORT=$((ID_PORT + 2))
HBBR_WS_PORT=$((RELAY_PORT + 2))

HBBS_CONF=/etc/systemd/system/rustdesk-hbbs.service.d/deployment.conf
HBBR_CONF=/etc/systemd/system/rustdesk-hbbr.service.d/deployment.conf
NFT_FILE=/etc/rustdesk-server/desktop-ports.nft

for f in "$HBBS_CONF" "$HBBR_CONF" "$NFT_FILE"; do
  [ -f "$f" ] || { echo "Missing file: $f" >&2; exit 1; }
done

OLD_ID_PORT=$(grep -oP '(?<=-p )[0-9]+' "$HBBS_CONF" | head -1 || true)
[ -n "$OLD_ID_PORT" ] || OLD_ID_PORT=21116
OLD_RELAY_PORT=$(grep -oP '(?<=-p )[0-9]+' "$HBBR_CONF" | head -1 || true)
[ -n "$OLD_RELAY_PORT" ] || OLD_RELAY_PORT=21117

STAMP=$(date +%Y%m%d%H%M%S)
for f in "$HBBS_CONF" "$HBBR_CONF" "$NFT_FILE"; do
  cp "$f" "$f.bak.$STAMP"
done
echo "Backups saved with suffix .bak.$STAMP"

# hbbs: point -r at the new relay port, then set -p to the new ID port.
RELAY_HOST=$(grep -oP '(?<=-r )[^ :]+' "$HBBS_CONF" | head -1)
sed -i "s|-r [^ ]*|-r $RELAY_HOST:$RELAY_PORT|" "$HBBS_CONF"
if grep -q '\-p [0-9]*' "$HBBS_CONF"; then
  sed -i "s|-p [0-9]*|-p $ID_PORT|" "$HBBS_CONF"
else
  sed -i "s|^ExecStart=/usr/bin/hbbs\(.*\)$|ExecStart=/usr/bin/hbbs\1 -p $ID_PORT|" "$HBBS_CONF"
fi

# hbbr: set -p to the new relay port.
if grep -q '\-p [0-9]*' "$HBBR_CONF"; then
  sed -i "s|-p [0-9]*|-p $RELAY_PORT|" "$HBBR_CONF"
else
  sed -i "s|^ExecStart=/usr/bin/hbbr\(.*\)$|ExecStart=/usr/bin/hbbr\1 -p $RELAY_PORT|" "$HBBR_CONF"
fi

# nftables: restrict the new websocket ports to loopback access.
sed -i "s|tcp dport { [0-9]*, [0-9]* }|tcp dport { $HBBS_WS_PORT, $HBBR_WS_PORT }|" "$NFT_FILE"

grep ExecStart "$HBBS_CONF" | grep -v '^ExecStart=$'
grep ExecStart "$HBBR_CONF" | grep -v '^ExecStart=$'
grep dport "$NFT_FILE"

systemctl daemon-reload
systemctl restart rustdesk-hbbs rustdesk-hbbr
systemctl restart rustdesk-desktop-ports.service
sleep 2

echo "--- listeners ---"
ss -tlnp | grep -E ":($ID_PORT|$RELAY_PORT|$HBBS_WS_PORT|$HBBR_WS_PORT)\b" || { echo "New ports are not listening." >&2; exit 1; }

if ss -tlnp | grep -qE ":($OLD_ID_PORT|$OLD_RELAY_PORT)\b"; then
  echo "Warning: an old port is still listening." >&2
fi

echo "--- client settings ---"
echo "ID server: <SERVER_IP>:$ID_PORT"
echo "Relay server: <SERVER_IP>:$RELAY_PORT"
echo "Key: unchanged (contents of /var/lib/rustdesk-server/id_ed25519.pub)"
