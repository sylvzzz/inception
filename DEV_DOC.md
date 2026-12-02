# Developer Documentation

How to set up, build, run and maintain the Inception project.

## 1. Set up the environment from scratch

### Prerequisites

- A Linux VM (Debian/Ubuntu recommended)
- Docker Engine and the Docker Compose plugin. Quick install:
  ```bash
  curl -fsSL https://get.docker.com -o get-docker.sh
  sudo sh get-docker.sh
  sudo usermod -aG docker $USER   # then log out and back in
  ```
- `make`, and `sudo` rights (`make clean` uses `sudo rm`)

### Repository layout

```
.
├── Makefile
├── secrets/                 # password files (git-ignored)
└── srcs/
    ├── docker-compose.yml
    ├── .env                 # non-secret settings (git-ignored)
    └── requirements/
        ├── mariadb/    (Dockerfile, conf/50-server.cnf, tools/mariadb.sh)
        ├── nginx/      (Dockerfile, conf/nginx.conf)
        └── wordpress/  (Dockerfile, conf/www.conf, tools/wordpress.sh)
```

### Configuration

1. **Domain.** Add to `/etc/hosts`:
   ```
   127.0.0.1   dbotelho.42.fr
   ```
2. **`srcs/.env`:**
   ```
   DOMAIN_NAME=dbotelho.42.fr
   DB_NAME=inception
   DB_USER=<database user for WordPress>
   DB_ADMIN=<database administrator user>
   WP_TITLE=Inception
   WP_ADMIN_USER=<WordPress administrator login>
   WP_ADMIN_EMAIL=<administrator email>
   WP_USER=<WordPress regular user login>
   WP_USER_EMAIL=<regular user email>
   ```

   | Variable | Used by | Purpose |
   |---|---|---|
   | `DOMAIN_NAME` | WordPress | Site URL (`https://<DOMAIN_NAME>`) |
   | `DB_NAME` | MariaDB, WordPress | Database name |
   | `DB_USER` | MariaDB, WordPress | Database user used by WordPress |
   | `DB_ADMIN` | MariaDB | Database administrator user |
   | `WP_TITLE` | WordPress | Site title |
   | `WP_ADMIN_USER` | WordPress | Administrator login (must not contain `admin`) |
   | `WP_ADMIN_EMAIL` | WordPress | Administrator email |
   | `WP_USER` | WordPress | Regular user login (role: author) |
   | `WP_USER_EMAIL` | WordPress | Regular user email |

3. **Secrets.** Create `secrets/` at the repository root with five files, each holding only the password:
   ```
   secrets/db_root_password
   secrets/db_admin_password
   secrets/db_password
   secrets/wp_admin_password
   secrets/wp_user_password
   ```
   They are mounted into containers at `/run/secrets/<name>` and read by the entrypoint scripts.
4. **Different user or home directory.** The data path `/home/dbotelho/data` is hard-coded in two places: the top of the `Makefile` (`HOME`) and the `device:` lines of the `volumes:` section in `srcs/docker-compose.yml`. Change both together.

## 2. Build and launch

| Command | What it does |
|---|---|
| `make` | Creates `~/data/{mariadb,wordpress,nginx}` and runs `docker compose up -d` in `srcs/`. Images are built automatically if they do not exist yet. |
| `make down` | `docker compose down`: removes containers and the network, keeps data. |
| `make restart` | `down` followed by `up -d`. |
| `make clean` | `sudo rm -rf` of the host data directories (website and database). Run `make down` first. |

`make` does not force a rebuild. After changing a Dockerfile, config file or script, rebuild explicitly:

```bash
cd srcs && docker compose up -d --build
```

Startup order: `mariadb` → `wordpress` → `nginx` (`depends_on`). On first start MariaDB creates the database, the `DB_USER` user and the `DB_ADMIN` user, and WordPress downloads and unpacks the latest WordPress release into its volume.

## 3. Manage containers and volumes

```bash
docker ps                            # running containers
docker ps -a                         # all containers
docker logs -f <nginx|wordpress|mariadb>
docker exec -it <container> bash     # shell inside a container
docker restart <container>

docker compose -f srcs/docker-compose.yml config   # validate the compose file
docker images
docker network inspect srcs_inception

docker volume ls
docker volume inspect srcs_mariadb_data
docker volume rm srcs_mariadb_data srcs_wordpress_data   # only after `make down`
```

Compose prefixes names with the project (folder) name, so run `docker volume ls` to see the exact names on your machine.

Useful checks:

```bash
docker exec -it mariadb mariadb -u root -p
docker exec nginx nginx -t
```

## 4. Where data is stored and how it persists

Two named volumes are declared with `driver: local` and bind options, so Docker stores their content in plain host directories:

| Volume | Container path | Host path | Content |
|---|---|---|---|
| `mariadb_data` | `/var/lib/mysql` | `/home/dbotelho/data/mariadb` | Database files |
| `wordpress_data` | `/var/www/html` | `/home/dbotelho/data/wordpress` | WordPress core, themes, plugins, uploads, `wp-config.php` |

NGINX mounts `wordpress_data` read-only to serve static files.

Persistence behaviour:

- Data survives `make down`, `make restart`, container recreation and image rebuilds.
- Data is lost only when the host directories are deleted (`make clean`).
- The initialisation steps are guarded: MariaDB only initialises when `/var/lib/mysql/mysql` does not exist, and WordPress only installs when `wp-config.php` does not exist. Editing a secret later therefore has no effect until the data is cleaned.
- All containers use `restart: always`, so they come back after a crash or reboot.
- The bind directories must exist before Compose starts, which is why `make` runs `mkdir -p` first. Running `docker compose up` by hand on a fresh machine requires creating them yourself.