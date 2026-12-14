# Docker Exment

This is a repository for building a Docker environment (nginx + PHP-FPM + database) to run [Exment](https://github.com/exceedone/exment) on top of [exment-boilerplate](https://github.com/exceedone/exment-boilerplate).
It supports MySQL, MariaDB and SQL Server.

It is also used by the automated tests (CI) of Exment.

## Requirements

- Docker with the Compose plugin (`docker compose`)
- `make`
- `git`

## Getting started

1. Clone this repository.

    ```bash
    $ git clone https://github.com/exceedone/docker-exment.git
    $ cd docker-exment
    ```

2. Clone [exment-boilerplate](https://github.com/exceedone/exment-boilerplate) into the `exment-boilerplate` folder inside this repository.
   The containers mount `./exment-boilerplate` as the Laravel application, so the folder name must be exactly `exment-boilerplate`.

    ```bash
    $ git clone https://github.com/exceedone/exment-boilerplate.git exment-boilerplate
    ```

3. If needed, edit `.env` in this repository (ports, PHP version, database passwords, etc.).
   Please change the default passwords when the environment is reachable from other machines.

4. Build the environment for your database (first time only). See the sections below.

5. Open http://localhost/admin in your browser and follow the Exment setup screen.
   (If you changed `EXMENT_DOCKER_HTTP_PORTS` in `.env`, use that port.)

### MySQL

```bash
# first time (recreates the containers, runs composer install, copies .env.mysql to .env, generates keys)
$ make mysql-init

# from the second time
$ make mysql-up
```

To try a branch or a tag of Exment that is not released yet (for example the `7.2` branch), add `EXMENT_REF`.
It clones or checks out Exment in `exment-boilerplate/exment` and exment-admin-core in `exment-boilerplate/exment-admin-core` (branch `EXMENT_ADMIN_CORE_REF`, default `master`), and installs them with `composer.dev.json`. The same works for `mariadb-init` and `sqlsrv-init`.

```bash
$ make mysql-init EXMENT_REF=7.2
```

### MariaDB

The container is MariaDB 10.11 (an LTS line; 10.4, used before, is no longer supported). The data of a 10.4 container is upgraded when 10.11 starts on it; take a backup first (`exment:backup`).

```bash
# first time
$ make mariadb-init

# from the second time
$ make mariadb-up
```

### SQL Server

```bash
# first time (also creates the database)
$ make sqlsrv-init

# from the second time
$ make sqlsrv-up
```

The SQL Server `sa` password is `EXMENT_DOCKER_SQLSRV_ROOT_PASSWORD` in `.env`. It must be a complex password, and it must match `DB_PASSWORD` in `exment-boilerplate/.env.sqlsrv`.

SQL Server needs a PHP version below 8.5 (`EXMENT_DOCKER_PHP_VERSION` in `.env`): the SQL Server drivers (sqlsrv / pdo_sqlsrv 5.12) do not build on PHP 8.5 yet, so the php image of 8.5 is made without them.

### The mysql and mysqldump clients in the PHP container

Exment runs `mysqldump` and `mysql` for `exment:backup` and `exment:restore`. In the PHP image they are the MariaDB 11.8 client (`default-mysql-client` on Debian trixie). Since MariaDB 11.4 this client verifies the server certificate by default. The MySQL 8.x container has a self-signed certificate and a MariaDB 10.x container offers no TLS, so without a setting the client cannot connect to them and the backup files come out empty.

The image therefore has `/etc/mysql/mariadb.conf.d/90-exment-client.cnf` (from `docker/php/mariadb-client.cnf`):

```
[client-mariadb]
ssl-verify-server-cert=0
```

The client still uses TLS when the server offers it, and connects without TLS when the server does not. This works with `mysql:8.4`, `mysql:8.0`, `mariadb:10.4`, `mariadb:10.11` and `mariadb:11.4`. Only the client is set; the database servers are not changed.

To verify the certificate (e.g. for a database outside this stack), pass `--ssl-verify-server-cert --ssl-ca=...`, or put `ssl-verify-server-cert=1` under `[client-mariadb]` in a file that is read later, such as `/etc/mysql/mariadb.conf.d/99-local.cnf` or `~/.my.cnf`. With `docker-compose.yml`, `docker/php/volumes/mysql-client.cnf` (mounted at `/etc/mysql/conf.d/client.cnf`) is read too.

### Previews of Office files (optional)

The file server of Exment can show Word, Excel and PowerPoint files as PDF. The conversion runs in a container of its own (`office`: [Gotenberg](https://gotenberg.dev/) with LibreOffice only), not in the PHP container.

1. Add `-f docker-compose.office.yml` when you start the containers:

    ```bash
    $ docker compose -f docker-compose.yml -f docker-compose.mysql.yml -f docker-compose.office.yml up -d
    ```

2. Add this line to `exment-boilerplate/.env`:

    ```
    EXMENT_FILE_SERVER_SOFFICE_URL=http://office:3000
    ```

- The converter opens no port to the outside. Only the PHP container reaches it, on an inner network that cannot reach the Internet, the cloud metadata or the database.
- Its disk is read only and it works in memory; it keeps no file after a conversion.
- Its limits are in `.env` (`EXMENT_DOCKER_OFFICE_*`): 1 CPU, 1 GB of memory, 120 seconds for a conversion, a queue of 10. When the queue is full it answers 429 and Exment asks again a little later.
- Exment converts a file the first time its preview is opened (not when it is uploaded) and keeps the PDF; two people opening it at once start one conversion.
- The image is about 1.5 GB.

### Full-text search with Meilisearch (optional)

Exment can search with [Meilisearch](https://www.meilisearch.com/). `docker-compose.meilisearch.yml` adds Meilisearch, the queue worker that keeps its index up to date, and the scheduler.

1. Put a master key in `.env` (16 characters or more; keep it secret):

    ```
    EXMENT_DOCKER_MEILISEARCH_MASTER_KEY=<the output of "openssl rand -hex 16">
    ```

2. Start the containers as every day. With the key in `.env`, `make mysql-up` (and `mariadb-up`, `sqlsrv-up`, `down`, `ps`, `logs`, `exec`) add `-f docker-compose.meilisearch.yml` by themselves, so php stays on the network of Meilisearch and `make down` stops it too:

    ```bash
    $ make mysql-up
    ```

    Without make, always give the three files (`docker compose -f docker-compose.yml -f docker-compose.mysql.yml -f docker-compose.meilisearch.yml up -d`): starting with two of them makes php again without the network of Meilisearch.

3. Set up Exment for it (once; it can be run again). `make meili-setup` waits until MySQL answers first (right after `up -d` it does not yet):

    ```bash
    $ make meili-setup
    ```

    It sets the queue to `database` in `exment-boilerplate/.env`, makes the tables, saves the host and the key in the system settings, builds the index, turns the search on and restarts the worker. The command comes with Exment 7.2.2 or later.

- Meilisearch opens no port to the outside. Only php, the worker and the scheduler reach it, on an inner network without the Internet. Its data is in the volume `meili-data-v1-60`.
- The scheduler runs `php artisan schedule:run` every minute (the daily repair of the index, and the other schedules of Exment). Do not add another one.
- Check it with `php artisan exment:meili-health --failed` in the php container.
- The version is `EXMENT_DOCKER_MEILISEARCH_VERSION` in `.env` (v1.60.1). Exment works with Meilisearch 1.10 or later; the search by meaning of Exment 8.1 needs 1.13 or later.

#### Upgrading from Meilisearch v1.10.3

Before, Meilisearch was v1.10.3 with its data in the volume `meili-data`. Meilisearch cannot open, or upgrade in place, the data of a version older than 1.12, so v1.60.1 uses a new volume `meili-data-v1-60` and starts empty. The index is made from the data of Exment: build it again once.

```bash
$ git pull                 # if you changed .env, set EXMENT_DOCKER_MEILISEARCH_VERSION=v1.60.1 yourself
$ make down
$ make mysql-up
$ make meili-setup         # builds the index again (or: php artisan exment:meili-index --fresh in the php container)
```

Until the index is built, the search finds nothing; the other pages of Exment work as before. When the search works, the old volume can be deleted: `docker volume ls` shows it (`<folder>_meili-data`), then `docker volume rm <folder>_meili-data`.

### Image versions

The images are fixed to a version line, so a rebuild does not jump to a new major version: `nginx:1.30` (web), `mysql:8.4`, `mariadb:10.11`, `redis:8.6`, `phpmyadmin:5.2`, `nginxproxy/nginx-proxy:1.11` (balancer; it moved from `jwilder/nginx-proxy`), `steveltn/https-portal:1`. Patch releases of each line are taken on `docker compose pull`. To move to a newer line, change the tag in the compose file.

## Other commands

| Command | Description |
| --- | --- |
| `make down` | Stop and remove the containers |
| `make ps` | Show the containers |
| `make logs` | Show the logs |
| `make logs-watch` | Follow the logs |
| `make php` | Open a shell in the PHP container |
| `make destroy` | Remove the containers, images and volumes (**the database data is deleted**) |

## Running the Exment tests

See [ExmentTest.md](ExmentTest.md) (Japanese).

### All the tests with every feature on

The CI runs the tests on a new database, where every feature of "Feature management" is off. A test that passes only because a feature is off fails on a site that uses it. To find such tests:

```bash
# DESTROYS THE DATABASE of this environment: only on a disposable one, never on one others use
$ make test-all-features CONFIRM=disposable
# options: SUITES="Unit Feature" (default: Unit Feature Browser), EXCEPT=maintenance_mode,... (left off), FILTER=FileServer
```

For each suite it runs `php artisan exment:inittest`, turns every feature on through Exment (`scripts/all-features.php`: `Features::definitions()` and `Features::save()`, as the page does; `EXMENT_FEATURES_LOCKED` is emptied for the run), then phpunit with a JUnit log. The failed tests are listed in `exment-boilerplate/storage/logs/all-features/failed.txt`, and the features of each run in `features-<suite>.txt` (a feature still off says why: locked, requires, ...). The features of plugins are there only when the plugins are installed.

`php storage/logs/all-features.php list` (in the php container, after a run) only lists the features and whether each is used; it changes nothing.
