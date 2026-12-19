# Developer Documentation
 
This document explains how a developer can set up the environment from scratch, build and launch the project, manage the containers and volumes, and understand where the data is stored. For day-to-day usage, see [USER_DOC.md](USER_DOC.md).
 
## 1. Prerequisites
 
The project must run inside a virtual machine.
 
| Requirement | Notes |
|---|---|
| Virtual machine | Debian or Ubuntu guest, 2 CPUs, 4 GB RAM and 25 GB of disk are comfortable. |
| User account | A regular user whose name is your 42 login. The data path is `/home/<login>/data`. |
| Docker Engine | Installed from Docker's official apt repository. |
| Docker Compose plugin | Provides the `docker compose` command (with a space). |
| `make`, `git`, `sudo`, `curl` | Needed by the Makefile and for setup. |
| Group membership | The user must be in the `docker` group (`sudo usermod -aG docker <login>`, then log out and in). |
| Free port | Port **443** must be free on the machine (`sudo ss -tlnp \| grep ':443'` prints nothing). |

Check the tools:
 
```bash
docker --version
docker compose version
make --version
```
 
## 2. Set up the environment from scratch
 
### 2.1 Get the project
 
```bash
git clone <repository-url> ~/inception
cd ~/inception
```
 
### 2.2 Create the environment file
 
`srcs/.env` is not stored in Git. Copy the template and fill in your values:
 
```bash
cp srcs/.env.example srcs/.env
```
 
Variables:
 
| Variable | Meaning |
|---|---|
| `LOGIN` | Your 42 login. Used in the volume paths (`/home/${LOGIN}/data`). |
| `DOMAIN_NAME` | `<login>.42.fr` |
| `MYSQL_DATABASE` | Name of the WordPress database. |
| `MYSQL_USER` | Database user used by WordPress. |
| `WP_TITLE` | Title of the WordPress site. |
| `WP_ADMIN_USER` | Administrator username. **Must not contain** `admin`, `Admin`, `administrator` or `Administrator`. |
| `WP_ADMIN_EMAIL` | Administrator e-mail. |
| `WP_USER` | Username of the second (regular) WordPress user. |
| `WP_USER_EMAIL` | E-mail of the second user. |
 
No password goes in `.env`.
 
### 2.3 Create the secrets
 
The `secrets/` folder is not stored in Git. Create the three files with simple alphanumeric values (quotes and special characters would break the SQL in the MariaDB entrypoint):
 
```bash
mkdir -p secrets
printf '%s' '<db user password>'   > secrets/db_password.txt
printf '%s' '<db root password>'   > secrets/db_root_password.txt
printf '%s\n%s\n' '<wp admin password>' '<wp user password>' > secrets/credentials.txt
chmod 600 secrets/*
```
 
`credentials.txt`: line 1 is the WordPress administrator's password, line 2 is the second user's password.
 
Verify that Git ignores them (nothing from `secrets/` or `srcs/.env` may appear):
 
```bash
git status --short
```
 
### 2.4 Point the domain to the machine
 
```bash
echo "127.0.0.1 <login>.42.fr" | sudo tee -a /etc/hosts
```
 
### 2.5 Host data folders
 
The Makefile creates them automatically (`/home/<login>/data/mariadb` and `/home/<login>/data/wordpress`). They must exist before `docker compose up`, because the volumes bind to them.
 
## 3. Project structure
 
```
.
├── Makefile
├── README.md
├── USER_DOC.md
├── DEV_DOC.md
├── secrets/                  (not in Git)
│   ├── credentials.txt
│   ├── db_password.txt
│   └── db_root_password.txt
└── srcs/
    ├── .env                  (not in Git)
    ├── .env.example
    ├── docker-compose.yml
    └── requirements/
        ├── mariadb/   { Dockerfile, .dockerignore, conf/50-custom.cnf, tools/entrypoint.sh }
        ├── wordpress/ { Dockerfile, .dockerignore, conf/www.conf,      tools/entrypoint.sh }
        └── nginx/     { Dockerfile, .dockerignore, conf/nginx.conf,    tools/entrypoint.sh }
```
 
Each service has its own Dockerfile, built from `debian:bookworm` (the penultimate stable Debian release). No image is pulled from Docker Hub except the Debian base, and the `latest` tag is never used: each image is named after its service with an explicit tag (`mariadb:1.0`, `wordpress:1.0`, `nginx:1.0`).
 
## 4. Build and launch
 
### 4.1 With the Makefile
 
The Makefile calls Docker Compose (`docker compose -f srcs/docker-compose.yml`).
 
| Target | What it does |
|---|---|
| `make` / `make all` / `make up` | Creates the data folders, builds the images and starts the stack in the background. |
| `make down` | Stops and removes containers and the network. Volumes and data are kept. |
| `make stop` / `make start` | Stops or restarts the containers without removing them. |
| `make logs` | Follows the logs of all services. |
| `make ps` | Shows the status of the services. |
| `make clean` | `down` plus removal of the volume objects and the project images. Host data is kept. |
| `make fclean` | `clean` plus deletion of `/home/<login>/data` (needs `sudo`). Full factory reset. |
| `make re` | `fclean` then `all`: rebuild everything from zero. |
 
### 4.2 With Docker Compose directly
 
```bash
docker compose -f srcs/docker-compose.yml up -d --build
docker compose -f srcs/docker-compose.yml down
docker compose -f srcs/docker-compose.yml ps
docker compose -f srcs/docker-compose.yml logs -f <service>
docker compose -f srcs/docker-compose.yml build <service>
docker compose -f srcs/docker-compose.yml restart <service>
```
 
Compose uses the folder of the compose file (`srcs`) as the project name, so objects are named `srcs_...` (for example `srcs_inception`, `srcs_mariadb_data`).
 
### 4.3 What happens at startup
 
1. **mariadb** starts. On the first run only, its entrypoint initializes the data directory and creates the database and the user from the secrets. A healthcheck (`mariadb-admin ping`) marks it healthy.
2. **wordpress** starts once MariaDB is healthy. On the first run only, its entrypoint downloads WordPress with WP-CLI, writes `wp-config.php`, installs the site and creates the two users.
3. **nginx** starts, generates a self-signed certificate (first run only) and serves HTTPS on port 443.
 
Each entrypoint ends with `exec "$@"`, so the real service (`mariadbd`, `php-fpm8.2 -F`, `nginx -g "daemon off;"`) becomes PID 1. No `tail -f`, `sleep infinity`, `while true` or `bash` is used to keep a container alive.
 
## 5. Manage containers and volumes
 
### Containers
 
```bash
docker ps                          # running containers
docker ps -a                       # including stopped ones
docker logs -f <container>         # follow logs
docker exec -it <container> sh     # shell inside a running container
docker top <container>             # processes (the first one is PID 1)
docker restart <container>
```
 
Containers use `restart: always`, so they restart after a crash. To test it:
 
```bash
docker kill nginx
docker ps          # nginx comes back
```
 
### Images
 
```bash
docker images      # each image has the service name and an explicit tag, never "latest"
```
 
### Volumes
 
```bash
docker volume ls
docker volume inspect srcs_mariadb_data
docker volume inspect srcs_wordpress_data
docker volume rm <name>            # only when no container uses it
```
 
The `inspect` output must show a path inside `/home/<login>/data/` (under `Options` → `device`).
 
### Network
 
```bash
docker network ls
docker network inspect srcs_inception   # lists the containers and their IPs
```
 
### Access the database
 
```bash
docker exec -it mariadb mariadb -u root -p
```
 
## 6. Where the data is stored and how it persists
 
| Data | Container path | Docker volume | Host path |
|---|---|---|---|
| WordPress database | `/var/lib/mysql` | `mariadb_data` | `/home/<login>/data/mariadb` |
| WordPress files | `/var/www/html` | `wordpress_data` | `/home/<login>/data/wordpress` |
 
- Both are **Docker named volumes**, declared in the top-level `volumes:` section of the compose file with the `local` driver and the options `type: none`, `o: bind`, `device: /home/${LOGIN}/data/...`. The services only refer to them by name, so they remain named volumes (not bind mounts in the service definition) while their data ends up on the host.
- `wordpress_data` is mounted in both the **wordpress** and **nginx** containers at the same path (`/var/www/html`). NGINX serves static files from it, and php-fpm finds the PHP files at the path NGINX sends.
- Data **survives** `make down`, `make stop`, container removal, image rebuilds and a reboot of the machine.
- Data is **deleted** by `make fclean` (and `make re`).
- First-time initialization runs only when the data directory is empty: the MariaDB entrypoint checks for `/var/lib/mysql/mysql`, and the WordPress entrypoint checks for `wp-config.php`. This makes the entrypoints idempotent. A consequence: **changing a password in `secrets/` or a value in `.env` has no effect on existing data**. Run `make fclean` then `make` to re-initialize.
 
### Persistence test
 
```bash
sudo reboot
# after the machine restarts
cd ~/inception && make
```
 
The site must come back with the same content (pages, comments, users).
 
## 7. Modifying the configuration
 
Where each setting lives:
 
| Setting | Files |
|---|---|
| NGINX HTTPS port (inside the container) | `srcs/requirements/nginx/conf/nginx.conf` (`listen 443 ssl`), `nginx/Dockerfile` (`EXPOSE`), `docker-compose.yml` (`ports`) |
| TLS versions | `nginx.conf` (`ssl_protocols TLSv1.2 TLSv1.3;`) |
| php-fpm port | `srcs/requirements/wordpress/conf/www.conf` (`listen = 9000`), `nginx.conf` (`fastcgi_pass wordpress:9000;`), `wordpress/Dockerfile` (`EXPOSE`) |
| MariaDB listen address | `srcs/requirements/mariadb/conf/50-custom.cnf` (`bind-address`) |
| MariaDB port | add `port=<n>` in `50-custom.cnf`, update the database host in `wordpress/tools/entrypoint.sh` (`--dbhost="mariadb:<n>"`), and the healthcheck if needed |
| Domain name | `DOMAIN_NAME` in `srcs/.env`, and the line in `/etc/hosts` |
 
After a change, rebuild and restart:
 
```bash
make down
make
```
 
If the change affects data created at first start (for example the database host written in `wp-config.php`), run `make re` instead.
 
## 8. Troubleshooting
 
| Problem | Cause and fix |
|---|---|
| `permission denied` on the Docker socket | The user is not in the `docker` group. Add it, then log out and in. |
| `error mounting ... no such file or directory` | The host data folders are missing. `make` creates them, or run `mkdir -p /home/<login>/data/{mariadb,wordpress}`. |
| WordPress log: `Database connection error (1130)` or `Access denied` (1045) | The MariaDB data directory was initialized earlier with different credentials, so the setup was skipped. Run `make fclean` then `make`. |
| WordPress log: `Too many positional arguments` | A stray space after a `\` or Windows line endings in an entrypoint script. Clean with `sed -i 's/\r$//; s/[ \t]*$//' srcs/requirements/*/tools/entrypoint.sh`, then rebuild. |
| `make` fails with `missing separator` | The Makefile recipe lines must start with a tab, not spaces. |
| A container restarts in a loop | Read `docker logs <container>`. |
| `Bind for 0.0.0.0:443 failed: port is already allocated` | Another program uses port 443. Stop it or free the port. |
| MariaDB never becomes healthy | Read `docker logs mariadb`. A stale data folder is the usual cause (see above). |
| Domain does not resolve | Add the `/etc/hosts` line (section 2.4). |
 
## 9. Security notes
 
- No password appears in any Dockerfile, in the compose file or in Git. Passwords are provided to containers as Docker secrets, mounted read-only under `/run/secrets/`.
- `secrets/` and `srcs/.env` are listed in `.gitignore`. Before every push, check `git status --short` and `git ls-files | grep -E 'secrets/|\.env$'` (it must print nothing).
- Only NGINX publishes a port (443). MariaDB (3306) and php-fpm (9000) are reachable only inside the Docker network.
- `network: host`, `links:` and `--link` are not used.
