# User Documentation
 
This document explains, in simple terms, how to use the Inception stack as an end user or administrator. For setup from scratch and technical details, see [DEV_DOC.md](DEV_DOC.md).
 
All commands are run from the root of the repository (the folder that contains the `Makefile`), inside the virtual machine.

## 1. What services are provided
 
The stack runs three services, each in its own Docker container, connected by a private Docker network named `inception`.
 
| Service | Role | Reachable from outside? |
|---|---|---|
| **NGINX** | Web server. Serves the website over HTTPS (TLS 1.2 / 1.3 only) and forwards PHP requests to WordPress. | Yes, on port **443** only |
| **WordPress + php-fpm** | The website and its administration panel. php-fpm executes the PHP code. | No (internal, port 9000) |
| **MariaDB** | The database that stores the WordPress content and users. | No (internal, port 3306) |
 
NGINX is the only entry point to the infrastructure. Port 80 (plain HTTP) is closed on purpose.
 
Data is kept in two persistent Docker volumes, stored on the host in `/home/mbelkass/data`:
 
- `mariadb`: the WordPress database.
- `wordpress`: the WordPress website files (themes, plugins, uploads).


## 2. Start and stop the project
 
| Action | Command |
|---|---|
| Build everything and start the stack | `make` |
| Stop and remove the containers (data is kept) | `make down` |
| Pause the containers without removing them | `make stop` |
| Resume paused containers | `make start` |
| Follow the logs of all services | `make logs` |
| Show the status of the services | `make ps` |
| Full reset: remove containers, images, volumes **and all data** | `make fclean` |

Notes:
 
- The first `make` takes a few minutes: it builds the three images, and WordPress installs itself on its first start.
- `make down` does **not** delete your website or database. They stay in `/home/mbelkass/data` and are used again the next time you run `make`.
- `make fclean` deletes everything, including the website content and the database. Use it only to start from scratch.
- If the virtual machine is rebooted, run `make` again. The containers also restart automatically after a crash.
 
## 3. Access the website and the administration panel
 
### One-time requirement: the domain name
 
The site is available at `https://mbelkass.42.fr`. This name must point to the virtual machine. Add this line to `/etc/hosts` on the machine where you open the browser (replace `mbelkass`):
 
```
127.0.0.1 mbelkass.42.fr
```
 
Command to add it once:
 
```bash
echo "127.0.0.1 mbelkass.42.fr" | sudo tee -a /etc/hosts
```
 
### Addresses
 
| What | Address |
|---|---|
| Public website | `https://mbelkass.42.fr` |
| Administration panel | `https://mbelkass.42.fr/wp-admin` |
 
### Browser warning
 
The site uses a **self-signed TLS certificate**, so the browser shows a warning such as "Your connection is not private". This is expected. Choose *Advanced*, then *Accept the risk and continue*.
 
### What you should and should not see
 
- You should see the configured WordPress website, not the WordPress installation page.
- `http://mbelkass.42.fr` (port 80) must **not** work. Only HTTPS on port 443 is available.
 
## 4. Locate and manage credentials
 
Credentials are never stored in the Git repository. They live in two local places that are ignored by Git.
 
| Location | What it contains |
|---|---|
| `srcs/.env` | Non-secret settings: domain name, database name, database user name, WordPress site title, and the **usernames and e-mails** of the two WordPress accounts. |
| `secrets/db_password.txt` | Password of the database user used by WordPress. |
| `secrets/db_root_password.txt` | Password of the database `root` account. |
| `secrets/credentials.txt` | WordPress passwords: **line 1** is the administrator's password, **line 2** is the second user's password. |
 
### The two WordPress accounts
 
| Account | Username | Password |
|---|---|---|
| Administrator | value of `WP_ADMIN_USER` in `srcs/.env` | line 1 of `secrets/credentials.txt` |
| Regular user | value of `WP_USER` in `srcs/.env` | line 2 of `secrets/credentials.txt` |
 
To read them:
 
```bash
grep -E 'WP_ADMIN_USER|WP_USER' srcs/.env
cat secrets/credentials.txt
```
 
### Changing a password
 
- **From the WordPress panel:** log in, open *Users*, edit the account and set a new password. This is the simplest way to change a WordPress password.
- **Database passwords:** these are applied only when the database is first created. To change them, edit the files in `secrets/`, then run `make fclean` followed by `make`. **This erases all data.**
 
Keep the `secrets/` folder and `srcs/.env` private. Never commit or share them.
 
## 5. Check that the services are running correctly
 
### Quick status
 
```bash
make ps
```
 
Expected result: three containers (`mariadb`, `wordpress`, `nginx`) with the state **Up**. `mariadb` should be marked **healthy**. Only `nginx` shows a published port (`0.0.0.0:443->443/tcp`). A container that keeps restarting indicates a problem.
 
### Logs
 
```bash
docker logs mariadb
docker logs wordpress
docker logs nginx
```
 
### Test the website from the terminal
 
```bash
curl -k -I https://mbelkass.42.fr
```
 
A `200` or `301` response means the web server, WordPress and the database work together. (`-k` accepts the self-signed certificate.)
 
Check that plain HTTP is refused:
 
```bash
curl -I http://mbelkass.42.fr
```
 
This must fail with "connection refused".
 
### Check the TLS version
 
```bash
openssl s_client -connect mbelkass.42.fr:443 -tls1_2 </dev/null 2>/dev/null | grep -E 'Protocol|Cipher'
openssl s_client -connect mbelkass.42.fr:443 -tls1_3 </dev/null 2>/dev/null | grep -E 'Protocol|Cipher'
```
 
Both should report a protocol and a cipher. An older protocol (TLS 1.0 or 1.1) must be refused.
 
### Check the database
 
```bash
docker exec -it mariadb mariadb -u root -p
```
 
Enter the root password (from `secrets/db_root_password.txt`), then:
 
```sql
SHOW DATABASES;
USE <database_name>;
SHOW TABLES;
SELECT user_mbelkass FROM wp_users;
```
 
The database named in `MYSQL_DATABASE` must exist and contain the `wp_` tables, and `wp_users` must list the two WordPress accounts. End every SQL command with `;`. Type `EXIT;` to leave.
 
### Check the volumes and the network
 
```bash
docker volume ls
docker volume inspect srcs_mariadb_data
docker network ls
```
 
The volume details must show a path inside `/home/mbelkass/data/`. The network list must include the project network (for example `srcs_inception`). The exact prefix depends on the project folder name.
 
## 6. Common problems
 
| Symptom | What to do |
|---|---|
| Browser cannot find `mbelkass.42.fr` | The line is missing in `/etc/hosts` (see section 3). |
| Browser shows a certificate warning | Expected with a self-signed certificate. Accept it. |
| `docker: permission denied` | Your user is not in the `docker` group. Log out and back in, or ask the administrator. |
| A container keeps restarting | Read its logs with `docker logs <name>`. |
| Site or database in a strange state after changing credentials | Run `make fclean` then `make` (this erases all data). |
 