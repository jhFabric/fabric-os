# Docker

**Planned.** Menu › Toolbox › Docker will become a plugin: a light manager
for Dockerfiles and compose projects in the spirit of Portainer — list the
containers and compose stacks, start, stop, show logs, pull and rebuild —
without a web interface.

Until then Docker is used from the terminal (`docker`, `docker compose`).
Docker without sudo is Menu › Setup › Security › Sudoless Docker (only shown
when a `docker` group exists); it makes the user a member of that group,
which is equivalent to root access.
