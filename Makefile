.PHONY: mysql-up mariadb-up sqlsrv-up php down destroy ps logs exec logs-watch meili-setup
.PHONY: mysql-init mariadb-init sqlsrv-init exment-ref app-init test-all-features

# EXMENT_REF: install this branch or tag of Exment (for example 7.2, or 7.2.1) instead of the
# release pinned in exment-boilerplate/composer.lock. It is cloned or checked out in
# exment-boilerplate/exment (exment-admin-core: EXMENT_ADMIN_CORE_REF, default master, in
# exment-boilerplate/exment-admin-core), and composer.dev.json / composer.dev.lock install them
# from those folders. Example: make mysql-init EXMENT_REF=7.2
EXMENT_REF ?=
EXMENT_ADMIN_CORE_REF ?= master
APP_DIR=exment-boilerplate

# Meilisearch (docker-compose.meilisearch.yml): with EXMENT_DOCKER_MEILISEARCH_MASTER_KEY in .env,
# every command below takes its file too, so that "make mysql-up" keeps php on the network of
# Meilisearch and "make down" stops it as well.
MEILI_COMPOSE := $(if $(shell grep -s -E '^EXMENT_DOCKER_MEILISEARCH_MASTER_KEY=.+' .env),-f docker-compose.meilisearch.yml,)
.PHONY: test-coverage-unit test-coverage-feature test-coverage-merge test-coverage test-browser test-reset

mysql-up:
	docker compose -f docker-compose.yml -f docker-compose.mysql.yml $(MEILI_COMPOSE) up -d
mariadb-up:
	docker compose -f docker-compose.yml -f docker-compose.mariadb.yml $(MEILI_COMPOSE) up -d
sqlsrv-up:
	docker compose -f docker-compose.yml -f docker-compose.sqlsrv.yml $(MEILI_COMPOSE) up -d
php:
	docker compose  -f docker-compose.yml exec php bash
down:
	docker compose  -f docker-compose.yml -f docker-compose.mysql.yml -f docker-compose.sqlsrv.yml -f docker-compose.mariadb.yml -f docker-compose.office.yml $(MEILI_COMPOSE) down
destroy:
	docker compose  -f docker-compose.yml -f docker-compose.mysql.yml -f docker-compose.sqlsrv.yml -f docker-compose.mariadb.yml -f docker-compose.office.yml $(MEILI_COMPOSE) down --rmi all --volumes --remove-orphans
ps:
	docker compose  -f docker-compose.yml -f docker-compose.mysql.yml -f docker-compose.sqlsrv.yml -f docker-compose.mariadb.yml -f docker-compose.office.yml $(MEILI_COMPOSE) ps
logs:
	docker compose  -f docker-compose.yml -f docker-compose.mysql.yml -f docker-compose.sqlsrv.yml -f docker-compose.mariadb.yml -f docker-compose.office.yml $(MEILI_COMPOSE) logs
exec:
	docker compose  -f docker-compose.yml -f docker-compose.mysql.yml -f docker-compose.sqlsrv.yml -f docker-compose.mariadb.yml -f docker-compose.office.yml $(MEILI_COMPOSE) exec
meili-setup:
	@test -n "$(MEILI_COMPOSE)" || { echo "set EXMENT_DOCKER_MEILISEARCH_MASTER_KEY in .env first (e.g. openssl rand -hex 16), then make mysql-up"; exit 1; }
	@echo "waiting for MySQL..."; for i in $$(seq 1 30); do docker compose -f docker-compose.yml -f docker-compose.mysql.yml exec -T mysql mysqladmin ping -h localhost --silent >/dev/null 2>&1 && break; sleep 2; done
	docker compose -f docker-compose.yml -f docker-compose.mysql.yml $(MEILI_COMPOSE) exec -T -u www-data php php artisan exment:meili-setup --no-interaction
logs-watch:
	docker compose logs --follow
mysql-init:
	@$(MAKE) exment-ref
	@$(MAKE) down
	@$(MAKE) mysql-up
	@$(MAKE) app-init ENV_FILE=.env.mysql

mariadb-init:
	@$(MAKE) exment-ref
	@$(MAKE) down
	@$(MAKE) mariadb-up
	@$(MAKE) app-init ENV_FILE=.env.mariadb

sqlsrv-init:
	@$(MAKE) exment-ref
	@$(MAKE) down
	@$(MAKE) sqlsrv-up
	@$(MAKE) ps
	@$(MAKE) logs
	docker compose -f docker-compose.yml -f docker-compose.sqlsrv.yml up -d --wait sqlsrv
	docker compose -f docker-compose.yml -f docker-compose.sqlsrv.yml run -T sqlsrv-create-db
	@$(MAKE) ps
	@$(MAKE) logs
	@$(MAKE) app-init ENV_FILE=.env.sqlsrv

# Check out EXMENT_REF (on the host, with git). Nothing when EXMENT_REF is empty.
exment-ref:
ifneq ($(EXMENT_REF),)
	@test -d $(APP_DIR)/exment || git clone -q https://github.com/exceedone/exment.git $(APP_DIR)/exment
	git -C $(APP_DIR)/exment fetch -q origin $(EXMENT_REF)
	git -C $(APP_DIR)/exment checkout -q --detach FETCH_HEAD
	@test -d $(APP_DIR)/exment-admin-core || git clone -q https://github.com/exceedone/exment-admin-core.git $(APP_DIR)/exment-admin-core
	git -C $(APP_DIR)/exment-admin-core fetch -q origin $(EXMENT_ADMIN_CORE_REF)
	git -C $(APP_DIR)/exment-admin-core checkout -q --detach FETCH_HEAD
	@echo "exment: $$(git -C $(APP_DIR)/exment log -1 --oneline)"
	@echo "exment-admin-core: $$(git -C $(APP_DIR)/exment-admin-core log -1 --oneline)"
endif

# The steps after the containers are up (ENV_FILE: .env.mysql, .env.mariadb or .env.sqlsrv).
# artisan runs as root, so .env, storage and bootstrap/cache are given back to www-data at the end:
# otherwise the web installer stops on "write permission" of .env and the template list fails (500).
app-init:
ifneq ($(EXMENT_REF),)
	docker compose -f docker-compose.yml exec -T php cp composer.dev.json composer.json
	docker compose -f docker-compose.yml exec -T php cp composer.dev.lock composer.lock
endif
	docker compose -f docker-compose.yml exec -T php bash -c "find . -path '*/.git' -prune -o -print0 | xargs -0 chown www-data:www-data"
	docker compose -f docker-compose.yml exec -T -e COMPOSER_PROCESS_TIMEOUT=600 php composer install
	docker compose -f docker-compose.yml exec -T php cp $(ENV_FILE) .env
	docker compose -f docker-compose.yml exec -T php php artisan key:generate
	docker compose -f docker-compose.yml exec -T php php artisan passport:key --force
	docker compose -f docker-compose.yml exec -T php chown -R www-data:www-data .env storage bootstrap/cache
ifneq ($(EXMENT_REF),)
	@docker compose -f docker-compose.yml exec -T php test -L vendor/exceedone/exment || { echo "vendor/exceedone/exment is not the folder exment: check composer.dev.json"; exit 1; }
endif

# --- Coverage targets -------------------------------------------------------
# COV_DIR: where per-suite *.cov dumps land (inside the container path).
COV_DIR=storage/logs/coverage
EXMENT_TESTS=./vendor/exceedone/exment/tests

# Run unit tests with --coverage-php so the merge step can pick them up.
test-coverage-unit:
	docker compose -f docker-compose.yml exec -T -e COMPOSER_PROCESS_TIMEOUT=0 php \
	  bash -c "mkdir -p $(COV_DIR) && php artisan exment:inittest --yes && php -d pcov.enabled=1 -d memory_limit=6144M vendor/bin/phpunit $(EXMENT_TESTS)/Unit --coverage-php $(COV_DIR)/unit.cov"

# Run feature tests with --coverage-php.
test-coverage-feature:
	docker compose -f docker-compose.yml exec -T -e COMPOSER_PROCESS_TIMEOUT=0 php \
	  bash -c "mkdir -p $(COV_DIR) && php artisan exment:inittest --yes && php -d pcov.enabled=1 -d memory_limit=6144M vendor/bin/phpunit $(EXMENT_TESTS)/Feature --coverage-php $(COV_DIR)/feature.cov"

# Merge .cov files and emit clover/html/text reports under $(COV_DIR)/merged/.
test-coverage-merge:
	docker compose -f docker-compose.yml exec -T php php -d memory_limit=10240M /usr/local/bin/merge-coverage.php

# One-shot: unit + feature + merge.
test-coverage:
	@$(MAKE) test-coverage-unit
	@$(MAKE) test-coverage-feature
	@$(MAKE) test-coverage-merge

# All the tests with every feature of "Feature management" on (DESTROYS THE DATABASE: a disposable
# environment only). CONFIRM=disposable; optional SUITES="Unit Feature Browser", EXCEPT=a,b, FILTER=...
test-all-features:
	@CONFIRM=$(CONFIRM) SUITES="$(SUITES)" EXCEPT="$(EXCEPT)" FILTER="$(FILTER)" bash scripts/test-all-features.sh

# The test data again (php artisan exment:inittest; DESTROYS THE DATABASE): before running the tests
# again on the same database with vendor/bin/phpunit directly (some tests leave data that a second
# run trips on). The targets above already do it before each suite.
test-reset:
	docker compose -f docker-compose.yml exec -T php php artisan exment:inittest --yes

# Browser tests segfault under PCOV; run them with pcov.enabled=0 and no coverage.
test-browser:
	docker compose -f docker-compose.yml exec -T -e COMPOSER_PROCESS_TIMEOUT=0 php \
	  bash -c "php artisan exment:inittest --yes && php -d pcov.enabled=0 vendor/bin/phpunit $(EXMENT_TESTS)/Browser --no-coverage"
