*This project has been created as part of the 42 curriculum by [dbotelho](https://github.com/sylvzzz)*

# Inception

## Description

Inception is a system administration project whose goal is to build a small web infrastructure with **Docker Compose**, running inside a virtual machine. Every service is built from its own `Dockerfile` on top of `debian:bookworm`, with no pre-built service images pulled from Docker Hub.

The stack is made of three containers:

| Service | Role |
|---|---|
| **NGINX** | Only public entry point. HTTPS on port 443, TLSv1.2/1.3, self-signed certificate. |
| **WordPress + php-fpm 8.2** | The website and its admin panel, reached by NGINX on port 9000. |
| **MariaDB** | Database for WordPress, reachable only on the internal Docker network. |

Data is persisted in two volumes (database and website files), and database passwords are provided through Docker secrets.

More information: see [USER_DOC.md](USER_DOC.md) (using the stack) and [DEV_DOC.md](DEV_DOC.md) (building and maintaining it).

## Instructions

### Prerequisites

- A Linux VM with Docker Engine, the Docker Compose plugin, `make` and `sudo`.
- A domain entry in `/etc/hosts`:
  ```
  127.0.0.1   dbotelho.42.fr
  ```

### Configuration

1. Create `srcs/.env`:
   ```
   DB_NAME=inception
   DB_USER=<database user>
   DB_ADMIN=<database admin user>
   ```
2. Create `secrets/db_root_password`, `secrets/db_admin_password` and `secrets/db_password`, each containing only the password.

Neither `srcs/.env` nor `secrets/` is committed to Git.

### Run

```bash
make            # create data folders and start the stack
make down       # stop the containers (data kept)
make restart    # restart the stack
make clean      # delete website and database data (run `make down` first)
```

Then open https://dbotelho.42.fr (accept the self-signed certificate warning). On a fresh install, WordPress shows its setup screen, where the administrator account is created, but for the purposes of the evaluation the website is already ready and wordpress already installed. The admin panel is at `/wp-admin`.

To rebuild images after changing a Dockerfile or script:

```bash
cd srcs && docker compose up -d --build
```

## Project description

### Use of Docker and sources included

Docker is used to isolate each service in its own container, so that each has its own filesystem, dependencies and process, and so the whole stack can be rebuilt identically with one command.

```
.
├── Makefile                          # entry point: start, stop, restart, clean
├── secrets/                          # password files (not committed)
└── srcs/
    ├── docker-compose.yml            # services, network, volumes, secrets
    ├── .env                          # non-secret settings (not committed)
    └── requirements/
        ├── mariadb/                  # Dockerfile, 50-server.cnf, mariadb.sh
        ├── nginx/                    # Dockerfile, nginx.conf
        └── wordpress/                # Dockerfile, www.conf, wordpress.sh
```

- **mariadb**: installs `mariadb-server`; `mariadb.sh` reads the secrets, initialises the database on first start (database, application user, admin user, root password) and finally runs `mariadbd` with `exec`.
- **wordpress**: installs `php-fpm` and `php-mysql`; `wordpress.sh` downloads WordPress on first start, writes `wp-config.php` using the database secret, and runs `php-fpm8.2 -F` in the foreground.
- **nginx**: installs `nginx` and `openssl`, generates a self-signed certificate at build time, serves the WordPress volume read-only and forwards `.php` requests to `wordpress:9000`.

### Main design choices

- One service per container, one `Dockerfile` per service, all based on `debian:bookworm`.
- Each container's main process runs as PID 1 through `exec` or a foreground flag, so Docker can stop it cleanly (see the technical notes below).
- NGINX is the only service that publishes a port (443), and only TLS is accepted.
- Initialisation scripts are idempotent: they only run when the volume is empty, so restarts never overwrite data.
- Containers use `restart: always` and `depends_on` for startup order (`mariadb` → `wordpress` → `nginx`).
- Passwords never appear in images, the compose file or Git.

### Virtual Machines vs Docker

| | Virtual machine | Docker |
|---|---|---|
| Isolation | Full OS with its own kernel, isolated by a hypervisor | Processes isolated by the host kernel (namespaces, cgroups) |
| Weight | Gigabytes, minutes to boot | Megabytes, seconds to start |
| Resource use | Reserves RAM and CPU for a whole OS | Shares the host kernel, uses only what the process needs |
| Portability | Disk images, heavy to move | Small images rebuilt from a Dockerfile |
| Security boundary | Stronger | Weaker, since the kernel is shared |
| Typical use | Running a different OS, strong isolation | Packaging and deploying applications |

Here a VM provides the host environment required by the subject, and Docker packages each service inside it.

### Secrets vs Environment Variables

| | Docker secrets | Environment variables |
|---|---|---|
| Storage | Files mounted at `/run/secrets/<name>` | Stored in the container's environment |
| Visibility | Not shown in `docker inspect` or inherited by child processes | Visible in `docker inspect`, `/proc/<pid>/environ` and often in logs |
| Fit | Passwords, keys, certificates | Non-sensitive configuration |

In this project passwords (`db_root_password`, `db_admin_password`, `db_password`) are secrets, read by the scripts with `cat /run/secrets/...`. Non-sensitive values (`DB_NAME`, `DB_USER`, `DB_ADMIN`) live in `srcs/.env`.

### Docker Network vs Host Network

| | Docker (bridge) network | Host network |
|---|---|---|
| Isolation | Containers get their own network namespace and private IPs | Container shares the host's network stack |
| Port exposure | Only ports explicitly published are reachable | Any port the container opens is open on the host |
| Service discovery | Containers reach each other by name (`mariadb`, `wordpress`) | None, everything goes through the host |
| Port conflicts | None between containers | Possible with host services |

A custom bridge network named `inception` is used. WordPress reaches `mariadb:3306` and NGINX reaches `wordpress:9000` internally; only port 443 of NGINX is published. Host networking would expose the database and php-fpm directly on the host.

### Docker Volumes vs Bind Mounts

| | Docker volumes | Bind mounts |
|---|---|---|
| Managed by | Docker (`/var/lib/docker/volumes`) | The user, any host path |
| Portability | Independent of host layout | Depends on a specific host path |
| Backup/inspection | Through Docker commands | Directly with normal file tools |
| Setup | Created automatically | The host directory must exist |

This project uses **named volumes** (`mariadb_data`, `wordpress_data`) declared with `driver_opts` of type `none` and `o: bind`. They are referenced by name in the compose file like regular volumes, while their data is stored in `/home/dbotelho/data/mariadb` and `/home/dbotelho/data/wordpress` on the host, as the subject requires. The directories are created by `make` before Compose starts.

## Technical notes

### PID 1

Docker communicates with PID 1, which should be the containerized application, not the shell executing the commands, so scripts use `exec`.

`exec` places the command as PID 1, making it the main process instead of the shell running the script.

#### Without exec

```bash
#!/bin/sh
sleep 300  # this becomes a child process - bad practice
```

```
docker exec test ps

PID   USER     TIME  COMMAND
    1 root      0:00 {script.sh} /bin/sh /script.sh
    7 root      0:00 sleep 300
    8 root      0:00 ps
```

#### With exec

```bash
#!/bin/sh
exec sleep 300  # this becomes PID 1 - best practice
```

```
docker exec test ps

PID   USER     TIME  COMMAND
    1 root      0:00 sleep 300
    8 root      0:00 ps
```

#### Showing a PID in C

```c
#include <stdio.h>
#include <unistd.h>

int main(void)
{
    printf("PID: %d\n", getpid());
    return 0;
}
```

## Resources

### Documentation and references

- Docker documentation: https://docs.docker.com/
- Dockerfile best practices: https://docs.docker.com/build/building/best-practices/
- Docker Compose file reference: https://docs.docker.com/compose/
- Docker secrets: https://docs.docker.com/compose/how-tos/use-secrets/
- Docker networking overview: https://docs.docker.com/engine/network/
- Docker volumes and bind mounts: https://docs.docker.com/engine/storage/
- NGINX documentation: https://nginx.org/en/docs/
- MariaDB Knowledge Base: https://mariadb.com/kb/en/documentation/
- WordPress documentation: https://wordpress.org/documentation/
- OpenSSL manual: https://docs.openssl.org/master/man1/openssl-req/

### Use of AI

AI (Claude) was used for the **documentation only**: drafting `USER_DOC.md`, `DEV_DOC.md` and this `README.md`, based on the project's own files (Makefile, compose file, Dockerfiles and scripts). All AI-generated text was reviewed and checked against the project before being kept.
