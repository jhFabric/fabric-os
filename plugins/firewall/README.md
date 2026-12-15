# Firewall

The plugin puts the firewall, ufw, into Menu › Setup › Security › Firewall.
ufw itself stays part of the core: `fabric-setup` switches it on with
incoming connections denied and outgoing allowed, and Setup › Security ›
SSHD adds and removes the rule for SSH. Removing this plugin removes only
the menu rows, never the firewall.

| Row | What it does |
|---|---|
| Show rules | the policy and every rule, numbered (`ufw status`) |
| Add rule | allow or deny a port (`8080`, `8080/tcp`, `6000:6010/udp`) from the local network, from anywhere or from one address or network, with an optional note; "anywhere" warns that the internet is included |
| Remove rule | pick one or several rules and delete them; a rule for port 22 is named as SSH's |
| Switch on / Switch off | by the current state; switching off asks to type `off` after a warning |

Every row runs in a terminal and asks for the password through sudo.
Whether the firewall is on is read from `/etc/ufw/ufw.conf` without sudo,
so the menu can tick the row and offer the right switch.
