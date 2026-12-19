*This project has been created as part of the 42 curriculum by mbelkass.*

# Inception

## Description

**Inception** is a system administration project of the 42 curriculum. The goal is to build a small, complete web infrastructure with **Docker** and **Docker Compose**, inside a virtual machine, following strict rules: every service is built from our own Dockerfile, runs in its own container, and nothing is pulled ready-made from Docker Hub (except the Debian base image).

The stack serves a WordPress website over HTTPS:

| Service | Role | Exposed |
|---|---|---|
| **NGINX** | Web server and the single entry point. TLS 1.2 / 1.3 only. | Port **443** |
| **WordPress + php-fpm** | The website and its administration panel. php-fpm executes the PHP code. NGINX is not installed in this container. | Internal (9000) |
| **MariaDB** | The database. NGINX is not installed in this container. | Internal (3306) |

Supporting elements:

- Two **named volumes**: one for the WordPress database and one for the WordPress files. Their data is stored on the host in `/home/<login>/data`.
- One **Docker bridge network** that connects the containers.
- Containers that **restart automatically** after a crash.
- A domain name, `mbelkass.42.fr`, that points to the local machine.
- Passwords handled with **Docker secrets**, other settings with a **`.env`** file.

```
Browser --HTTPS:443--> [ nginx ] --FastCGI:9000--> [ wordpress / php-fpm ] --SQL:3306--> [ mariadb ]
                           |                              |                                  |
                           +---- wordpress_data ----------+                           mariadb_data
                                 (website files)                                      (database files)
```

More documentation:

- [USER_DOC.md](USER_DOC.md): how to use the stack (start, stop, access, credentials, checks).
- [DEV_DOC.md](DEV_DOC.md): how to set up, build and maintain the project.

## Instructions

All commands run inside the virtual machine, from the root of the repository.

### Prerequisites

- A Debian (or Ubuntu) virtual machine whose user is your 42 login.
- Docker Engine, the Docker Compose plugin, `make` and `git`.
- Your user in the `docker` group.
- Port 443 free.

### 1. Get the project

```bash
git clone <repository-url> ~/inception
cd ~/inception
```

### 2. Create the configuration (not stored in Git)

```bash
cp srcs/.env.example srcs/.env      # then edit the values
mkdir -p secrets
printf '%s' '<db user password>'  > secrets/db_password.txt
printf '%s' '<db root password>'  > secrets/db_root_password.txt
printf '%s\n%s\n' '<wp admin password>' '<wp user password>' > secrets/credentials.txt
chmod 600 secrets/*
```

The WordPress administrator's username must not contain `admin`, `Admin`, `administrator` or `Administrator`. Use simple alphanumeric passwords.

### 3. Point the domain to the machine

```bash
echo "127.0.0.1 mbelkass.42.fr" | sudo tee -a /etc/hosts
```

### 4. Build and run

```bash
make
```

The first run builds the three images and installs WordPress automatically.

### 5. Use it

| What | Where |
|---|---|
| Website | `https://mbelkass.42.fr` |
| Administration panel | `https://mbelkass.42.fr/wp-admin` |

The browser warns about the certificate because it is self-signed. This is expected.

### Makefile targets

| Command | Effect |
|---|---|
| `make` | Create data folders, build the images, start the stack. |
| `make down` | Stop and remove the containers (data is kept). |
| `make stop` / `make start` | Pause and resume the containers. |
| `make logs` / `make ps` | Follow the logs / show the status. |
| `make clean` | Remove containers, volume objects and project images. |
| `make fclean` | `clean` plus deletion of `/home/<login>/data`. |
| `make re` | Rebuild everything from zero. |

## Project description

### Use of Docker in this project

Docker packages each service with its dependencies into an **image**, and runs it as an isolated **container**. Docker Compose describes the whole stack (services, network, volumes, secrets, restart policy) in one file, `srcs/docker-compose.yml`, and the **Makefile** is the entry point that calls it.

Each service has its own Dockerfile under `srcs/requirements/<service>/`:

```
srcs/
├── docker-compose.yml
├── .env.example               (the real .env is not in Git)
└── requirements/
    ├── mariadb/    Dockerfile, conf/50-custom.cnf, tools/entrypoint.sh
    ├── wordpress/  Dockerfile, conf/www.conf,      tools/entrypoint.sh
    └── nginx/      Dockerfile, conf/nginx.conf,    tools/entrypoint.sh
secrets/                       (not in Git)
```

Sources included in the repository:

- **Dockerfiles**: install the service from the Debian package repositories, copy the configuration and the entrypoint script, and define how the service starts.
- **Configuration files** (`conf/`): `nginx.conf` (HTTPS on 443, TLS 1.2/1.3, FastCGI to `wordpress:9000`), `www.conf` (php-fpm pool listening on TCP 9000), `50-custom.cnf` (MariaDB listening on all container interfaces).
- **Entrypoint scripts** (`tools/`): initialize each service on its first start (database and users, WordPress download and installation with WP-CLI, self-signed certificate) and then start the real service as PID 1.
- **Compose file and Makefile**: build, network, volumes, secrets, restart policy, healthcheck.

### Main design choices

- **Base image**: `debian:bookworm`, the penultimate stable Debian release (the current stable is Debian 13 "trixie"). The tag is pinned, and `latest` is never used. Every image is named after its service with an explicit tag (`mariadb:1.0`, `wordpress:1.0`, `nginx:1.0`).
- **One process per container, running as PID 1 in the foreground**: `mariadbd`, `php-fpm8.2 -F` and `nginx -g "daemon off;"`. Each entrypoint script ends with `exec "$@"`, so the service replaces the shell and receives signals correctly. No `tail -f`, `sleep infinity`, `while true` or `bash` is used to keep a container alive.
- **Idempotent initialization**: the setup runs only when the data directory is empty (the MariaDB script checks for `/var/lib/mysql/mysql`, the WordPress script for `wp-config.php`). Restarting a container never re-initializes existing data.
- **Startup order**: WordPress waits for a **healthcheck** on MariaDB (`depends_on` with `condition: service_healthy`) instead of sleeping or looping in a script.
- **Automatic WordPress installation** with WP-CLI, so the WordPress installation page is never shown. Two users are created, and the administrator's name avoids the forbidden words.
- **TLS**: NGINX only enables `TLSv1.2` and `TLSv1.3`. A self-signed certificate is generated on the first start, and port 80 is not listened on.
- **php-fpm over TCP**: the default Unix socket cannot be used between containers, so the pool listens on port 9000.
- **No password in any Dockerfile or in Git**: passwords are Docker secrets, and the other settings come from `.env`. `secrets/` and `srcs/.env` are listed in `.gitignore`.

### Comparisons

#### Virtual Machines vs Docker

| | Virtual machine | Docker container |
|---|---|---|
| Isolation | A full guest operating system with its own kernel, on top of a hypervisor. | Isolated processes that share the host kernel (Linux namespaces and cgroups). |
| Size | Gigabytes (a whole OS). | Megabytes to a few hundred MB (only the application and its dependencies). |
| Startup | Minutes. | Seconds or less. |
| Resource use | High: each VM reserves RAM and CPU for a whole OS. | Low: containers use only what their process needs. |
| Isolation strength | Stronger (separate kernels). | Weaker (shared kernel). |
| Portability | Heavy disk images. | An image runs the same everywhere Docker runs. |

In this project the VM is the safe host required by the subject, and Docker runs the services inside it. Containers make it fast to rebuild each service from scratch and keep the services separated from each other, without the cost of one VM per service.

#### Secrets vs Environment Variables

| | Docker secrets | Environment variables |
|---|---|---|
| Where the value lives | A file mounted read-only in the container at `/run/secrets/<name>`. | A variable in the process environment. |
| Visibility | Not shown by `docker inspect`, not inherited by child processes. | Visible with `docker inspect` and `docker exec env`, easily leaked in logs or crash dumps. |
| Best for | Passwords and other confidential values. | Non-sensitive configuration (domain name, user names, database name). |

This project uses **secrets** for the three password files (`db_password`, `db_root_password`, `credentials`) and **environment variables** from `.env` for everything that is not confidential. Both are kept out of Git.

#### Docker Network vs Host Network

| | Docker (bridge) network | Host network |
|---|---|---|
| Isolation | Containers get their own network namespace and private IPs. | The container shares the host's network stack. |
| Service discovery | Containers find each other by service name through Docker's built-in DNS (on user-defined networks). | No names, and everything uses the host's addresses. |
| Ports | Only explicitly published ports are reachable from outside. | Every port the container opens is open on the host, with possible conflicts. |
| In this project | Used: the `inception` bridge network. | Forbidden by the subject (`network: host`, `--link`, `links:`). |

With the bridge network, WordPress reaches the database at `mariadb:3306` and NGINX reaches php-fpm at `wordpress:9000`, while only NGINX publishes a port (443).

#### Docker Volumes vs Bind Mounts

| | Named volume | Bind mount |
|---|---|---|
| Managed by | Docker (`docker volume` commands). | The user, as a plain host path. |
| Definition | Declared by name and referenced by name. | The host path is written in the service definition. |
| Portability | Independent of the host's directory layout. | Depends on a specific host path and its permissions. |
| In this project | Required for the database and the website files. | Not allowed for these two storages. |

The subject requires **named volumes** whose data ends up in `/home/<login>/data`. This is achieved by declaring the volumes in the top-level `volumes:` section with the `local` driver and the options `type: none`, `o: bind`, `device: /home/${LOGIN}/data/...`. The services refer to them only by name (`mariadb_data`, `wordpress_data`), so they remain Docker volumes (visible in `docker volume ls` and `docker volume inspect`) while their data is stored in the required host folder.

## Resources

### References

- Docker documentation: https://docs.docker.com/
- Dockerfile reference: https://docs.docker.com/reference/dockerfile/
- Dockerfile best practices: https://docs.docker.com/build/building/best-practices/
- Docker Compose documentation: https://docs.docker.com/compose/
- Docker Compose secrets: https://docs.docker.com/compose/how-tos/use-secrets/
- Docker volumes: https://docs.docker.com/engine/storage/volumes/
- Docker networking: https://docs.docker.com/engine/network/
- Debian releases: https://www.debian.org/releases/
- NGINX documentation: https://nginx.org/en/docs/
- NGINX SSL module: https://nginx.org/en/docs/http/ngx_http_ssl_module.html
- PHP-FPM manual: https://www.php.net/manual/en/install.fpm.php
- WP-CLI handbook and commands: https://wp-cli.org/ and https://developer.wordpress.org/cli/commands/
- MariaDB documentation: https://mariadb.com/kb/en/documentation/
- OpenSSL documentation: https://www.openssl.org/docs/

Topics studied: containers vs virtual machines, images and layers, PID 1 and signal handling in containers, foreground vs daemon processes, named volumes, bridge networks and service-name DNS, Docker secrets, TLS and self-signed certificates, FastCGI.

### Use of AI

An AI assistant (Claude, by Anthropic) was used as a learning and review tool during the project, for these tasks:

- **Learning and explanations**: understanding Docker concepts (images, containers, layers, volumes, networks, Compose, PID 1, secrets) and the difference between containers and virtual machines.
- **Drafting**: first versions of the Dockerfiles, configuration files, entrypoint scripts, `docker-compose.yml`, `Makefile`, and of the documentation files (`README.md`, `USER_DOC.md`, `DEV_DOC.md`).
- **Debugging**: interpreting error messages and logs (Docker permission errors, MariaDB access errors 1130 and 1045, WP-CLI argument errors) and finding their causes.
- **Review**: checking the project against the subject and the evaluation sheet.

All generated content was read, typed or adapted, built and tested by me in the virtual machine, and I can explain every line of it. AI was not used to bypass the project's rules, and no credentials were shared with it.