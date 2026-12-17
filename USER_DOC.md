# User guide — Inception

This guide explains how to use and check the Inception website once its Debian
virtual machine has been configured. For installation from scratch, local secret
generation, and technical details, see [DEV_DOC.md](DEV_DOC.md).

Run the commands below **inside the virtual machine**, from the repository root.
Docker and the five local files in `secrets/` must already be available.

## 1. Services provided

The project runs three services together:

| Service | Purpose | Accessible from outside the VM? |
| --- | --- | --- |
| NGINX | Serves the website over HTTPS | Yes, on port 443 |
| WordPress with PHP-FPM | Provides the website and administration panel | Through NGINX |
| MariaDB | Stores WordPress content, settings, and accounts | No |

WordPress and MariaDB communicate inside the Docker network. There is no
separate public database or WordPress port.

The initial WordPress installation contains two accounts:

| Username | Role | Intended use |
| --- | --- | --- |
| `siteowner` | Administrator | Manage the website, settings, and users |
| `writer` | Author | Write and publish posts |

## 2. Start and stop the project

To build the images and start all services:

```sh
make
```

`make up` does the same thing. Both commands rebuild the images and recreate
the containers. On the first launch, WordPress also has to download and install
its files, so the website may take a little longer to become available.

To stop the project:

```sh
make down
```

This stops and removes the project's containers and network. It does **not**
remove the WordPress site or database. Run `make` again to start the services
with the existing data.

The Makefile currently provides `make`, `make up`, and `make down`. It does not
provide `make stop`, `make clean`, or `make fclean`.

## 3. Access the website

Open these addresses in a browser:

| Destination | Address |
| --- | --- |
| Public website | `https://rexposit.42.fr/` |
| WordPress login and administration | `https://rexposit.42.fr/wp-admin/` |

Sign in with `siteowner` to manage the site, or with `writer` to use the author
account. Their initial passwords are stored in local secret files, as explained
below.

The domain must resolve to an address that reaches port 443 of the VM. For
example, when VirtualBox NAT forwards the host's port 443 to the VM's port 443,
the host can map `rexposit.42.fr` to `127.0.0.1` in its hosts file. This mapping
belongs on the computer running the browser; changing `/etc/hosts` inside the
VM alone does not configure the host browser. See [DEV_DOC.md](DEV_DOC.md) for
the VM and networking setup.

The project uses a locally generated, self-signed TLS certificate. A browser
may warn that its issuer is not trusted. Check that you are connecting to your
own VM at `rexposit.42.fr` before proceeding.

## 4. Locate and manage credentials

The account names and site settings are in `srcs/.env`. The passwords and TLS
files are kept locally in the repository's `secrets/` directory, which is
ignored by Git:

| File | Purpose |
| --- | --- |
| `secrets/wp_admin_password.txt` | Initial password for `siteowner` |
| `secrets/wp_user_password.txt` | Initial password for `writer` |
| `secrets/db_password.txt` | Password used by WordPress to connect to MariaDB |
| `secrets/nginx.crt` | TLS certificate served by NGINX |
| `secrets/nginx.key` | Private key for that certificate |

Open a password file **locally in the VM** when you need its initial value.
Do not paste passwords into the documentation, commit them to Git, or share
the private key. The database password is for the services; it is not a
WordPress login password.

The WordPress password files are used when the accounts are first created.
If an account's password is later changed in WordPress, its secret file does
not automatically change and may no longer contain the current password.

To change your WordPress password while signed in, open the dashboard, go to
**Users → Profile**, choose a new password, and save the profile. An
administrator can manage other accounts under **Users → All Users**. Simply
editing a secret file and running `make` will **not** reset an existing
WordPress account.

The same applies to the database account: changing
`secrets/db_password.txt` alone does not change the password already stored
in MariaDB and can prevent WordPress from connecting. Coordinate an existing
database password change with the project maintainer; see
[DEV_DOC.md](DEV_DOC.md) for its initialization behavior.

## 5. Check that everything is running

From the repository root in the VM:

```sh
sudo docker compose -f srcs/docker-compose.yml ps
```

The expected result is three running services: `mariadb`, `wordpress`, and
`nginx`. MariaDB should eventually show **healthy**. WordPress and NGINX do
not have healthchecks in this configuration, so `Up` alone does not prove that
the website is ready.

Test the HTTPS response directly from inside the VM:

```sh
curl -k -I --resolve rexposit.42.fr:443:127.0.0.1 \
  https://rexposit.42.fr/
```

After installation finishes, the expected response is `HTTP/1.1 200 OK`.
`--resolve` makes this particular test reach the VM's own port 443 without
depending on DNS. `-k` allows the self-signed certificate for this local
check. Finally, open the public website and `/wp-admin/` in the browser to
confirm that both pages load through your normal access route.

If a service does not start or the site is still unavailable, check its
recent logs:

```sh
sudo docker compose -f srcs/docker-compose.yml logs --tail=50 mariadb wordpress nginx
```

| Symptom | First thing to check |
| --- | --- |
| MariaDB shows `health: starting` shortly after `make` | Give its first initialization a little time, then run `ps` again. |
| Containers are running but the site is not ready | Check the WordPress logs; NGINX can start before WordPress completes its first installation. |
| The VM's `curl --resolve` works but the host browser cannot find the domain | Check the host's domain mapping and the route or VirtualBox port forwarding to the VM. |
| WordPress rejects an initial password | Confirm the username and whether that account's password was changed after installation. The local secret contains the initial value only. |
| A service exits or MariaDB becomes unhealthy | Read that service's logs. For setup or configuration issues, follow [DEV_DOC.md](DEV_DOC.md). |

The database and WordPress files persist in Docker named volumes backed by
`/home/rexposit/data/mariadb` and `/home/rexposit/data/wordpress` inside the
VM. They survive `make down` and container recreation. Do not remove those
directories if you want to keep the site.