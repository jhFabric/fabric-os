# Docker

Menu › Toolbox › Docker is the `docker` add-on (*Install* while it is
missing): a light manager for compose projects, containers and images,
without a web interface.

- **Compose projects** — up, down, restart, pull and up, logs, status, edit
  the compose file, open its folder.
- **Containers** — logs, a shell inside, restart, stop, start, remove.
- **Images** — layers; Del removes one. **Clean up** prunes what is unused.
- **Hosts** — the same rows for another machine over SSH (a Docker
  context, e.g. the home server); *Add a host* makes one.

Docker without sudo is Menu › Setup › Security › Passwordless › Docker (only
shown when a `docker` group exists); it makes the user a member of that
group, which is equivalent to root access.
