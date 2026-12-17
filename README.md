*This project has been created as part of the 42 curriculum by rexposit.*

# Inception

`Inception` is a 42 Madrid system administration project built with Docker.

The goal is to create a small web infrastructure inside a virtual machine. Docker Compose builds and runs three services: an NGINX server with HTTPS, a WordPress website with PHP-FPM, and a MariaDB database. The website and database use persistent volumes so their data survives container recreation.

---

## Table of Contents

* [Description](#description)
* [Project Rules](#project-rules)
* [Project Description](#project-description)
* [Implementation Overview](#implementation-overview)
* [Instructions](#instructions)
* [Testing](#testing)
* [Project Structure](#project-structure)
* [What I Learned](#what-i-learned)
* [Resources](#resources)
* [Author](#author)

---

## Description

The project runs inside a Debian virtual machine. Its three services are built from the Dockerfiles in this repository and managed together through `srcs/docker-compose.yml`.

| Service | Role | Image |
| --- | --- | --- |
| NGINX | Receives HTTPS requests and serves the website | `nginx:inception` |
| WordPress | Runs the website using PHP-FPM | `wordpress:inception` |
| MariaDB | Stores WordPress content, settings, and users | `mariadb:inception` |

Only NGINX publishes a port on the virtual machine: **443**. WordPress and MariaDB communicate over a private Docker bridge network. A fresh installation creates two WordPress accounts: `siteowner` with the administrator role and `writer` with the author role.

For instructions aimed at someone using the website, see [USER_DOC.md](USER_DOC.md). For virtual machine setup, secret generation, and implementation details, see [DEV_DOC.md](DEV_DOC.md).

---

## Project Rules

The mandatory infrastructure follows these constraints:

* Each service runs in its own container and has its own Dockerfile.
* The images are built from Debian Bookworm rather than using ready-made NGINX, WordPress, or MariaDB images.
* NGINX is the only entry point and accepts HTTPS connections on port 443 using TLS 1.2 or TLS 1.3.
* WordPress runs with PHP-FPM and connects to MariaDB through the Docker network.
* The database and WordPress files are stored in two Docker named volumes.
* Containers have a restart policy and run their main service in the foreground.
* The initial WordPress installation contains an administrator and a second, non-administrator user.
* Passwords and the TLS private key are kept in local files under `secrets/`, outside Git.

---

## Project Description

### Virtual Machines vs Docker

The virtual machine provides a separate operating system in which the project runs. It is the environment where Docker Engine is installed and where the website's port 443 is exposed.

Docker containers run **inside** that VM. They share its kernel while isolating the three services and their dependencies. This lets the project build, start, stop, and recreate its infrastructure through Docker Compose without installing NGINX, WordPress, and MariaDB directly on the VM.

### Secrets vs Environment Variables

`srcs/.env` contains non-secret configuration such as the domain name, database name, WordPress site title, and initial account names. Compose passes these values to the services that need them.

Passwords and TLS files are stored separately in `secrets/`. Compose mounts each file into the appropriate container under `/run/secrets/`. The directory is ignored by Git and must be generated locally on each new VM. Keeping these values in local secret files avoids putting credentials in the tracked `.env` file or Dockerfiles.

### Docker Network vs Host Network

All three services join the dedicated `inception_net` bridge network. Containers can reach one another by service name: NGINX sends PHP requests to `wordpress:9000`, and WordPress connects to `mariadb`.

The containers do not use the host network. Only NGINX maps its port 443 to port 443 of the VM; neither WordPress nor MariaDB publishes a port on the VM.

### Docker Volumes vs Bind Mounts

Compose attaches the named volumes `db_data` and `wp_data` to the services. MariaDB stores its files in `db_data`, while WordPress stores its files in `wp_data`. NGINX also mounts the WordPress volume read-only to serve static files.

These named volumes use the local volume driver's bind options to place their data in `/home/rexposit/data/mariadb` and `/home/rexposit/data/wordpress` on the VM. The services refer to **named volumes**, while the volume configuration determines their host directories. Their contents remain available after `make down` and container recreation.

---

## Implementation Overview

A request reaches NGINX over HTTPS. NGINX serves static files from the WordPress volume and forwards PHP requests to WordPress's PHP-FPM process. WordPress retrieves and updates site data through MariaDB.

The first startup also initializes persistent data:

1. MariaDB prepares its data directory, database, and application user if they do not already exist.
2. Compose waits for the MariaDB healthcheck before starting WordPress.
3. WordPress downloads its files and creates the site and initial accounts if they do not already exist.
4. NGINX starts after the WordPress container has started and serves the site over HTTPS.

NGINX does not wait for WordPress to **finish** its first installation, so the website may take a little longer to become available on a fresh VM. Later starts reuse the existing WordPress and MariaDB data.

---

## Instructions

### Prerequisites

Run the project **inside a Debian VM** with Git, Make, OpenSSL, Docker Engine, and the Docker Compose plugin installed. The user must be able to run `sudo`, and port 443 must be available in the VM.

The repository expects the VM user to be `rexposit`: both the Makefile and Compose configuration use `/home/rexposit/data`. If the VM uses a different username, update those paths before the first launch. Detailed prerequisites and VM configuration are documented in [DEV_DOC.md](DEV_DOC.md).

### Clone and prepare the project

```sh
git clone https://github.com/raulrecrec/42_Inception.git
cd 42_Inception
```

The repository already includes `srcs/.env` with non-secret site settings. Before running `make` on a new VM, create these **five local files**:

```text
secrets/db_password.txt
secrets/wp_admin_password.txt
secrets/wp_user_password.txt
secrets/nginx.crt
secrets/nginx.key
```

Follow [DEV_DOC.md](DEV_DOC.md) for the exact commands to generate the passwords and a certificate matching `rexposit.42.fr`. These files are deliberately absent from the repository.

### Build and start

```sh
make
```

`make` runs the `up` target. It creates the host data directories, builds the three images, and starts the services with Docker Compose. It recreates the containers on each run while preserving their volume data.

To check their status:

```sh
sudo docker compose -f srcs/docker-compose.yml ps
```

MariaDB should eventually report `healthy`; WordPress and NGINX should be running.

### Access the website

Once WordPress has finished its initial installation:

* Website: `https://rexposit.42.fr/`
* Administration: `https://rexposit.42.fr/wp-admin/`

The computer running the browser must resolve `rexposit.42.fr` to an address that reaches port 443 of the VM. With VirtualBox NAT, this can be done by forwarding a host port to the VM and configuring the domain on the **host** computer. The VM's `/etc/hosts` file alone does not configure the host browser.

The locally generated certificate is self-signed, so the browser may display a certificate warning. Confirm that the address reaches your own VM before accepting it for local testing. The initial account names are in `srcs/.env`; their initial passwords are in the corresponding local files under `secrets/`.

### Stop

```sh
make down
```

This removes the project's containers and network. It does not remove its named volumes or the WordPress and database files. Run `make` again to start the same site.

---

## Testing

Check the HTTPS response from **inside the VM**, independently of the host computer's DNS configuration:

```sh
curl -k -I --resolve rexposit.42.fr:443:127.0.0.1 \
  https://rexposit.42.fr/
```

After installation, the expected response is `HTTP/1.1 200 OK`. Here, `--resolve` directs this request to the VM's local port 443, and `-k` permits the self-signed certificate for this test.

Check the services and inspect their recent logs if needed:

```sh
sudo docker compose -f srcs/docker-compose.yml ps
sudo docker compose -f srcs/docker-compose.yml logs --tail=50 mariadb wordpress nginx
```

The project was also checked by opening the website and WordPress login, verifying the `siteowner` and `writer` accounts, and recreating the containers with `make` while retaining WordPress data. Further diagnostic commands and persistence details are in [DEV_DOC.md](DEV_DOC.md).

---

## Project Structure

| Path | Purpose |
| --- | --- |
| `Makefile` | Creates the data directories and runs the Compose `up` and `down` commands |
| `srcs/docker-compose.yml` | Defines services, images, network, secrets, and volumes |
| `srcs/.env` | Stores non-secret database and WordPress settings |
| `srcs/requirements/mariadb/` | MariaDB image, configuration, and initialization script |
| `srcs/requirements/wordpress/` | WordPress/PHP-FPM image, configuration, and initialization script |
| `srcs/requirements/nginx/` | NGINX image and HTTPS server configuration |
| `DEV_DOC.md` | VM setup, secret generation, architecture, and maintenance |
| `USER_DOC.md` | Website access, accounts, service controls, and basic checks |
| `secrets/` | Locally generated passwords and TLS files; ignored by Git |

The database and WordPress data directories are created at `/home/rexposit/data/` on the VM. They are outside the repository.

---

## What I Learned

This project gave me practical experience with building service images from Dockerfiles, defining dependencies and networks in Docker Compose, configuring NGINX with TLS and FastCGI, initializing WordPress and MariaDB, handling local credentials, and preserving application data when containers are recreated.

It also made me distinguish between a container starting and an application being ready: MariaDB has a healthcheck that WordPress waits for, while a fresh WordPress installation can still be in progress when NGINX starts.

---

## Resources

### Documentation

* [Docker overview](https://docs.docker.com/get-started/docker-overview/) — containers, images, and the Docker Engine.
* [Docker Compose documentation](https://docs.docker.com/compose/) — defining and running a multi-service application.
* [Compose startup order](https://docs.docker.com/compose/how-tos/startup-order/) — service dependencies and healthchecks.
* [Docker volumes](https://docs.docker.com/engine/storage/volumes/) — persistent data and volume configuration.
* [Docker Compose secrets](https://docs.docker.com/compose/how-tos/use-secrets/) — mounting local secret files into services.
* [NGINX documentation](https://nginx.org/en/docs/) — web server and FastCGI configuration.
* [WP-CLI command reference](https://developer.wordpress.org/cli/commands/) — installing WordPress and creating users.
* [MariaDB documentation](https://mariadb.com/kb/en/) — database server administration.

### AI Usage

AI assistance was used to explain unfamiliar Docker, Compose, TLS, NGINX, WordPress, and MariaDB concepts; discuss configuration choices.

---

## Author

```text
Project developed by: rexposit
42 Madrid student.
```