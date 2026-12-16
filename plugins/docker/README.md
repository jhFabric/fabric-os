# Docker

A light manager for Docker and compose projects, in the spirit of
Portainer without a web page: *Menu › Toolbox › Docker*. An add-on; the
Toolbox row is there on every system, with *Install* while the plugin is
missing (`fabric-plugin act on docker`).

| Row | What it does |
|---|---|
| Set up | (until `docker.socket` is enabled) in a terminal: `docker`, `docker-compose`, `docker-buildx`, `docker.socket` on, then the offer of Docker without sudo (the `docker` group, as good as root) |
| Compose projects | every project `docker compose ls -a` knows, with its state; Enter: **Up**, **Down**, **Restart**, **Pull and up**, **Logs**, **Status**, **Edit the compose file**, **Its folder** |
| Containers | every container with its state; Enter: **Logs**, **Shell**, **Restart**, **Stop**, **Start**, **Remove** |
| Images | Enter shows the layers, Del removes one |
| Hosts | **Choose** the Docker the rows show — this machine or a host over SSH (Del removes one); **Add a host** makes a context `ssh://HOST` |
| Start a compose file | a file chooser, then `docker compose up -d` (this machine) |
| Clean up | `docker system df`, then `docker system prune` after asking |

Hosts are Docker contexts, the same `docker context ls` shows. Compose reads
its files where it runs, so on a remote host the project's commands run
there over SSH (`ssh HOST docker compose -p NAME -f FILE …`) and editing
opens the file there in a terminal. A list that cannot reach Docker says
why (not running, no rights, host unreachable). The launcher has *Docker:
compose projects*. Everything is `bin/fabric-docker`.
