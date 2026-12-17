# Developer guide — Inception

This guide describes the repository as implemented. It is for someone who needs to
set up the VM, reproduce the stack, understand its startup sequence, and maintain
it. Commands below run **inside the Debian VM**, from the repository root, unless
the text explicitly says otherwise. For using the WordPress site, see the
separate user documentation.

## 1. What runs

Docker Compose builds three images from this repository's Debian Bookworm
Dockerfiles. The `inception` Compose project creates one bridge network and two
persistent volumes.

| Service | Image | Process | Internal connection | Host port |
| --- | --- | --- | --- | --- |
| `nginx` | `nginx:inception` | NGINX in the foreground | FastCGI to `wordpress:9000` | TCP 443 |
| `wordpress` | `wordpress:inception` | PHP-FPM 8.2 in the foreground | MariaDB at `mariadb:3306` | None |
| `mariadb` | `mariadb:inception` | MariaDB server in the foreground | Accepts WordPress on the Compose network | None |

A browser connects to NGINX over HTTPS. NGINX serves static files from the
WordPress volume and passes PHP requests to PHP-FPM. WordPress reads and writes
its database through MariaDB. Only NGINX publishes a port on the VM. The
`inception_net` network lets containers resolve the service names `wordpress`
and `mariadb`; neither backend publishes a host port.

The main configuration is in [`srcs/docker-compose.yml`](srcs/docker-compose.yml).
The service Dockerfiles, configurations, and entrypoint scripts live under
`srcs/requirements/{nginx,wordpress,mariadb}/`. The root [`Makefile`](Makefile)
is the entry point for building and running the stack.

## 2. Prerequisites and machine-specific settings

- A Debian VM with working internet access, `sudo`, Git, Make, OpenSSL, and curl.
- Docker Engine running in the VM, with the Docker Compose plugin (`docker
  compose`). Follow the [official Debian installation guide](https://docs.docker.com/engine/install/debian/)
  if they are missing. The commands in the Makefile invoke Docker through
  `sudo`, so membership in the `docker` group is not required.
- Port 443 available **inside the VM**. To browse from a host machine using
  VirtualBox NAT, also forward host TCP 443 to guest TCP 443 and make
  `rexposit.42.fr` resolve to the host's forwarded address. For local host-only
  access, an entry such as `127.0.0.1 rexposit.42.fr` in the **host** machine's
  hosts file works. Host port 443 must also be free. SSH forwarding, if used,
  is separate from the website's port.

The current configuration is specific to the login `rexposit`: the Makefile
creates `/home/rexposit/data/{mariadb,wordpress}`, and Compose binds its volumes
to those exact paths. If the VM uses another login, change **both** `DATA_DIR`
in the Makefile and both `device:` paths in `srcs/docker-compose.yml` before
running `make`. The domain is also fixed in `srcs/.env` and the NGINX
`server_name`; change both if using another domain, then generate a matching
certificate. WordPress records its URL on first installation, so changing the
domain later also requires updating the installed WordPress `home` and `siteurl`
options.

From a fresh VM, install the ordinary host tools if needed, then clone:

```sh
sudo apt update
sudo apt install -y git make openssl curl
git clone https://github.com/raulrecrec/42_Inception.git
cd 42_Inception
sudo docker version
sudo docker compose version
```

The repository tracks `srcs/.env`. It contains names and site settings, **not
passwords**:

| Variable | Current value | Used for |
| --- | --- | --- |
| `DOMAIN_NAME` | `rexposit.42.fr` | WordPress installation URL |
| `MYSQL_DATABASE` | `wordpress` | Database name and WordPress DB configuration |
| `MYSQL_USER` | `wpuser` | Database account and WordPress DB configuration |
| `WP_TITLE` | `Inception` | Initial site title |
| `WP_ADMIN_USER` / `WP_ADMIN_EMAIL` | `siteowner` / `siteowner@example.com` | Initial administrator |
| `WP_USER` / `WP_USER_EMAIL` | `writer` / `writer@example.com` | Initial author |

Inspect or edit `srcs/.env` before the **first** launch. Most of these values
configure persistent WordPress or database state during initial setup; changing
the file later does not rename existing accounts or databases.

## 3. Create local secrets and a TLS certificate

The five files below are required before `make`. They live in `secrets/` at
the repository root, which is ignored by Git. Never commit their contents.

| Local file | Mounted in container | Consumer |
| --- | --- | --- |
| `secrets/db_password.txt` | `/run/secrets/db_password` | MariaDB and WordPress |
| `secrets/wp_admin_password.txt` | `/run/secrets/wp_admin_password` | WordPress initial administrator creation |
| `secrets/wp_user_password.txt` | `/run/secrets/wp_user_password` | WordPress initial author creation |
| `secrets/nginx.crt` | `/run/secrets/nginx.crt` | NGINX TLS certificate |
| `secrets/nginx.key` | `/run/secrets/nginx.key` | NGINX TLS private key |

Generate a **fresh** set on each new VM, from the repository root:

```sh
umask 077
mkdir -p secrets
chmod 700 secrets
openssl rand -hex 24 > secrets/db_password.txt
openssl rand -hex 24 > secrets/wp_admin_password.txt
openssl rand -hex 24 > secrets/wp_user_password.txt
openssl req -x509 -newkey rsa:2048 -sha256 -nodes -days 365 \
  -keyout secrets/nginx.key -out secrets/nginx.crt \
  -subj '/CN=rexposit.42.fr' \
  -addext 'subjectAltName=DNS:rexposit.42.fr'
chmod 600 secrets/*
openssl x509 -in secrets/nginx.crt -noout -subject -ext subjectAltName
```

The generated certificate is self-signed. A browser will warn that it cannot
verify the issuer; `curl -k` below bypasses verification **for the local test**.
It does not make the certificate trusted. The certificate's hostname must match
the domain used to access the site.

Compose mounts these files into only the services that need them. WordPress's
entrypoint copies its three secrets into `/run/wordpress/` with permissions
readable by `www-data`. Its `wp-config.php` evaluates a PHP expression that
reads the copied database password at runtime; it does not store that password
as a plain value in the persistent configuration file.

## 4. Build and start

Check the Compose file, then start the whole stack:

```sh
sudo docker compose -f srcs/docker-compose.yml config --quiet
make
sudo docker compose -f srcs/docker-compose.yml ps
```

`make` is an alias for `make up`. Its recipe creates the two host data
directories with `sudo`, then runs
`sudo docker compose -f srcs/docker-compose.yml up -d --build --force-recreate`.
It builds all three images and recreates containers, including on subsequent
runs; it does **not** reset the database or WordPress files. The first run may
take longer because Docker installs packages and the WordPress entrypoint
downloads WordPress with WP-CLI.

Compose waits until the MariaDB healthcheck passes before creating WordPress.
It starts NGINX after WordPress has started, but does not wait for WordPress to
finish installing the site. On a fresh install, allow a little time before
interpreting a transient web error as a failure. `restart: unless-stopped`
applies to all three services.

To stop and remove the project's containers and network:

```sh
make down
```

`make down` runs `docker compose down` without `-v`. It preserves the named
volumes and the data in `/home/rexposit/data`. A later `make` reuses that data.
Do not delete those host directories when you intend to keep the site.

## 5. Initialization and persistence

On an empty MariaDB data directory, `srcs/requirements/mariadb/tools/init.sh`
installs the database system tables. If its `.inception_initialized` marker is
absent, it starts a temporary server without network access, reads
`db_password`, creates the configured database and `MYSQL_USER` account,
grants that account access, shuts the temporary server down, writes the
marker, and starts the normal server. The healthcheck probes MariaDB over TCP.

The WordPress entrypoint (`srcs/requirements/wordpress/tools/init.sh`) downloads
WordPress if its files are missing, creates `wp-config.php` if missing, and
sets its database password expression on each startup. It runs `wp core
install` only if WordPress is not already installed. It creates the `writer`
account with the `author` role only if that user does not exist. Finally it
replaces the entrypoint process with foreground PHP-FPM.

| Compose volume | VM directory | Container use | Survives container recreation? |
| --- | --- | --- | --- |
| `db_data` | `/home/rexposit/data/mariadb` | MariaDB `/var/lib/mysql` | Yes |
| `wp_data` | `/home/rexposit/data/wordpress` | WordPress `/var/www/html`; NGINX reads it (`:ro`) | Yes |

Compose names these volumes `inception_db_data` and `inception_wp_data` because
the project name is `inception`. They use the local volume driver with bind
options pointing to the directories above. The network is named
`inception_inception_net`.

The initialization checks have an important consequence: replacing a password
file after installation does **not** update existing MariaDB or WordPress
accounts. MariaDB skips its creation SQL when its marker exists; the initial
WordPress account creation is likewise skipped. WordPress does reread the
database password secret on startup, so changing that file alone would make
its configured password disagree with the existing MariaDB account. Rotate an
existing site's credentials in the corresponding service as a planned change,
then update the secret files consistently; do not treat a new `make` as a
password reset.

This is a fresh-install recipe, not a byte-for-byte build lock: the Dockerfiles
use `debian:bookworm` and install packages from Debian repositories, and the
WordPress Dockerfile downloads WP-CLI at build time. The entrypoint downloads
WordPress on an empty volume. Available package and WordPress versions can
therefore change over time even with the same repository commit.

## 6. Verify and diagnose

Use the following commands inside the VM. `--resolve` targets this VM's
loopback address without depending on DNS or editing `/etc/hosts`.

```sh
COMPOSE='sudo docker compose -f srcs/docker-compose.yml'
$COMPOSE ps
$COMPOSE logs --tail=50 mariadb wordpress nginx
$COMPOSE exec mariadb mariadb-admin ping
$COMPOSE exec nginx nginx -t
$COMPOSE exec -u www-data wordpress sh -c \
  'HOME=/tmp wp user list --path=/var/www/html --fields=user_login,roles --format=table'
curl -k -I --resolve rexposit.42.fr:443:127.0.0.1 \
  https://rexposit.42.fr/
```

Expected results: MariaDB becomes `healthy`; all three services remain `Up`;
`mariadb-admin` reports that `mysqld is alive`; NGINX reports a valid
configuration; WordPress lists `siteowner` as `administrator` and `writer` as
`author`; and the HTTPS request returns HTTP 200 after installation completes.
The two WordPress accounts are created on an empty installation only.

To confirm which host directories back the named volumes:

```sh
sudo docker volume inspect inception_db_data inception_wp_data \
  --format '{{.Name}} | {{json .Options}}'
```

| Symptom | Check |
| --- | --- |
| Compose says a secret file is missing | Confirm all five filenames in `secrets/` and run `sudo docker compose -f srcs/docker-compose.yml config --quiet`. |
| MariaDB does not become healthy | Inspect `$COMPOSE logs mariadb`, the secret file, and the VM data directory's existence and permissions. WordPress waits for this healthcheck. |
| WordPress is not ready yet | Inspect `$COMPOSE logs wordpress` for download, installation, or database errors; the NGINX dependency checks startup order, not WordPress readiness. |
| Port 443 cannot bind | Check what else uses VM port 443; if using VirtualBox NAT, check the host's forwarded port separately. |
| Browser says the domain does not exist | Check the **host** DNS/hosts mapping and VirtualBox port forwarding. A working `curl --resolve` inside the VM tests a different path. |
| Browser warns about the certificate | This is expected for the generated self-signed certificate. Verify its hostname and identity before accepting it locally. |

## References

- [Inception subject, public mirror (version 4.0)](https://github.com/Godot04/Inception/blob/master/en.subject.pdf). Compare this mirror against the subject currently supplied by 42 for assessment-specific details.
- [Docker Engine installation on Debian](https://docs.docker.com/engine/install/debian/).
- [Docker Compose startup order and healthchecks](https://docs.docker.com/compose/how-tos/startup-order/).
- [Docker Compose secrets](https://docs.docker.com/compose/how-tos/use-secrets/).
- [Docker Compose `down`](https://docs.docker.com/reference/cli/docker/compose/down/).
- [WP-CLI commands](https://developer.wordpress.org/cli/commands/).
