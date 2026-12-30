#!/bin/sh
# The command of the container "scheduler" (docker-compose.yml).

# the tests of a CI run set their own data and times: no schedule beside them
if [ -n "$CI" ]; then
  echo "CI run: the scheduler is not started."
  exec sleep infinity
fi

# before "make mysql-init" (or mariadb, sqlsrv) and the setup screen there is nothing to run
ready() {
  [ -f vendor/autoload.php ] && [ -f .env ] || return 1
  [ "$(php artisan exment:check-connection 2>/dev/null)" = "Connected" ] || return 1
  php -r 'require "vendor/autoload.php"; $app = require "bootstrap/app.php";
    $app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();
    $app->make("db")->connection()->getSchemaBuilder()->hasTable("systems") || exit(1);
    exit(Exceedone\Exment\Model\System::initialized() ? 0 : 1);' >/dev/null 2>&1
}
said=
until ready; do
  [ -n "$said" ] || { echo "Waiting for Exment to be set up."; said=1; }
  sleep 30
done

echo "The scheduler of Exment is started."
# one line a minute ("No scheduled commands are ready to run") is not kept; the errors are
exec php artisan schedule:work >/dev/null
