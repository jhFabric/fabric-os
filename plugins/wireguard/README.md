# WireGuard

The WireGuard button lists the WireGuard connections NetworkManager knows
and switches them on and off without a password prompt. Tunnels are
imported into NetworkManager by the user (`nmcli connection import type
wireguard file <conf>`); `wireguard-tools` is only needed for tunnels set
up by hand.
