# RustDesk Relay Server

## Install the server

- Install the rustdesk-server-hbbs and rustdesk-server-hbbr packages from the RustDesk server GitHub releases on an Ubuntu VPS with a public IP. Version 1.1.16 is the verified version.

- Confirm both systemd units run as the rustdesk-server user with `systemctl is-active rustdesk-hbbs rustdesk-hbbr`.

- Confirm the default listeners with `ss -tlnp`. hbbs listens on 21115, 21116 and 21118. hbbr listens on 21117 and 21119.

- Read the public key from `/var/lib/rustdesk-server/id_ed25519.pub`. Treat the private key in the same directory as a secret that never leaves the server.

## Configure the client

- Set the ID server to `<SERVER_IP>:21116` and the relay server to `<SERVER_IP>:21117`.

- Set Key to the exact contents of `id_ed25519.pub`.

- Leave the API server empty. The open source hbbs does not listen on port 21114, so the in-app login cannot work, and remote control does not need it.

## Change to common ports

- Use the `-p` flag on both services when the client network blocks the default ports. hbbs listens on the given port minus 1 for the NAT test, the given port for rendezvous, and the given port plus 2 for the websocket. hbbr listens on the given port for relay and the given port plus 2 for the websocket.

- Pick ports above 1024 when the services run as an unprivileged user, since they cannot bind ports below 1024 without extra capabilities. Port 443 is a common choice only when no other service uses it.

- Edit the drop-in files at `/etc/systemd/system/rustdesk-hbbs.service.d/deployment.conf` and `/etc/systemd/system/rustdesk-hbbr.service.d/deployment.conf`. Add `-p <ID_PORT>` to the hbbs ExecStart line and update its `-r` relay address to `<SERVER_IP>:<RELAY_PORT>`. Add `-p <RELAY_PORT>` to the hbbr ExecStart line. Keep the `-k` key argument unchanged.

- Run `scripts/change-ports.sh <ID_PORT> <RELAY_PORT>` on the server to apply these edits, reload systemd, restart both services and verify the listeners.

- Update the nftables file at `/etc/rustdesk-server/desktop-ports.nft` so the websocket ports match the new derived ports, then restart `rustdesk-desktop-ports.service`. The file restricts websocket listeners to loopback access.

- Verify with `ss -tlnp` that only the new ports listen and the old ones are gone. Update the client ID server and relay server ports to match. The key stays the same.

## Verify the deployment

- Check both services are active and read the hbbs journal for its listening lines and the public key with `journalctl -u rustdesk-hbbs --no-pager -n 20`.

- Confirm a client registration in the journal. Look for `update_pk` lines with the peer id and the client public IP, and for `IP change` lines when the client switches networks.

- Confirm the client Key matches the server public key file exactly. A mismatch blocks connections.

## Troubleshoot a failed connection

- Start on the server, not the client. Check the services are active, the ports listen, and the journal shows the client registering. No journal entry after the failure means the client traffic never reached the server.

- Treat a `Failed to connect to <SERVER_IP>:21116` error as a network path problem when the server is healthy. Campus and dorm networks often block nonstandard outbound ports, so the fix is a VPN tunnel that exits at the server, or moving the services to common ports as above.

- Expect a client on a VPN that exits at the same server to reach hbbs, since its traffic exits at the server and connects locally. A client with the VPN off on a restrictive network fails the same way.

- Treat a `Connection refused` error on port 21114 from the login screen as proof the phone reaches the server combined with an unavailable API. Do not chase the login screen. Close it and connect by remote ID instead.

- Re-check the journal after each client retry. A fresh `update_pk` entry proves the path works, and its source IP shows which network the client used.

## Available connectors

- Use `muse.connector_search` to find other connectors and `muse.skill_search` to find related skills.

- If nothing here fits, look on the web for a maintained API or MCP server and set it up with [Custom Connectors and MCPs](/opt/muse/skills/custom-connector-setup/SKILL.md), or build a custom connector.
