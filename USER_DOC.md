# User Documentation

Guide for end users and administrators of the Inception stack.

## 1. Services provided

| Service | Container | Role |
|---|---|---|
| **NGINX** | `nginx` | Web server and the only public entry point. Serves HTTPS on port 443 (TLSv1.2 / TLSv1.3) with a self-signed certificate. |
| **WordPress (php-fpm 8.2)** | `wordpress` | The website and its administration panel. Listens on port 9000, reachable only from NGINX. |
| **MariaDB** | `mariadb` | Database used by WordPress. Reachable only inside the private `inception` Docker network. |

Only port **443** is exposed to the host.

## 2. Start and stop the project

Run these from the repository root.

| Action | Command |
|---|---|
| Start (creates data folders, starts containers) | `make` |
| Stop (data is kept) | `make down` |
| Restart | `make restart` |
| Delete all stored data (website and database) | `make down` then `make clean` |

`make clean` permanently deletes the website files and the database. The next `make` starts from a blank installation.

## 3. Access the website and administration panel

Map the domain to your machine by adding this line to `/etc/hosts` (on Windows: `C:\Windows\System32\drivers\etc\hosts`):

```
127.0.0.1   dbotelho.42.fr
```

- **Website:** https://dbotelho.42.fr
- **Administration panel:** https://dbotelho.42.fr/wp-admin

The certificate is self-signed, so the browser shows a security warning. This is expected; accept it to continue.

WordPress is installed automatically on first start, so there is no setup screen. Two accounts are created:

| Account | Login | Role |
|---|---|---|
| Administrator | `WP_ADMIN_USER` from `srcs/.env` | Full access to `/wp-admin` |
| Regular user | `WP_USER` from `srcs/.env` | Author (can write posts, no site settings) |

Log in at `/wp-admin` with the administrator login and the password stored in `secrets/wp_admin_password`.

## 4. Locate and manage credentials

Credentials are kept out of the Docker images and out of Git.

| What | Where |
|---|---|
| Database name, database user, database admin user (not secret) | `srcs/.env` (`DB_NAME`, `DB_USER`, `DB_ADMIN`) |
| WordPress site title, domain, logins and emails (not secret) | `srcs/.env` (`WP_TITLE`, `DOMAIN_NAME`, `WP_ADMIN_USER`, `WP_ADMIN_EMAIL`, `WP_USER`, `WP_USER_EMAIL`) |
| Database root password | `secrets/db_root_password` |
| Database admin password | `secrets/db_admin_password` |
| Database user password (also used by WordPress) | `secrets/db_password` |
| WordPress administrator password | `secrets/wp_admin_password` |
| WordPress regular user password | `secrets/wp_user_password` |

Each secrets file contains only the password, on a single line.

**Changing a password or an `.env` value:** the database and WordPress are initialised only once, so editing a secret file or `.env` is not enough. Run `make down`, `make clean`, edit the file, then `make`. This wipes the site, so back up anything you need first. Alternatively, WordPress passwords can be changed from the administration panel (Users → Profile) without wiping anything.

Never commit `secrets/` or `srcs/.env`.

## 5. Check that the services are running

**Containers** (all three must show `Up`):

```
docker ps
```

**Logs:**

```
docker logs nginx
docker logs wordpress
docker logs mariadb
```

**Quick checks:**

- https://dbotelho.42.fr loads the WordPress site (or its setup screen on first run).
- `docker exec -it mariadb mariadb -u root -p` opens a database prompt after you enter the root password.
- `docker exec nginx nginx -t` reports the NGINX configuration as OK.

If a container is not running, read its logs, then try `make restart`.