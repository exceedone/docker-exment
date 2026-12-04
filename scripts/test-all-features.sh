#!/bin/bash
# Run the Exment tests with every feature of "Feature management" turned on, to find the tests
# that pass only because a feature is off (as on the new database of the CI).
#
# DESTROYS THE DATABASE (php artisan exment:inittest before each suite). Only on a disposable
# environment, never on one others use. It asks for CONFIRM=disposable.
#
#   make test-all-features CONFIRM=disposable [SUITES="Unit Feature Browser"] [EXCEPT=a,b] [FILTER=...]
#
# For each suite: exment:inittest, then all the features on (scripts/all-features.php, through
# Features::save), then phpunit with a JUnit log. At the end, the tests that failed, by suite,
# in exment-boilerplate/storage/logs/all-features/failed.txt.
set -u
cd "$(dirname "$0")/.."
if [ "${CONFIRM:-}" != "disposable" ]; then
    echo "This destroys the database of this environment. Run it only on a disposable one:"
    echo "  make test-all-features CONFIRM=disposable"
    exit 1
fi
SUITES="${SUITES:-}"; SUITES="${SUITES:-Unit Feature Browser}"
EXCEPT="${EXCEPT:-}"
FILTER="${FILTER:-}"
TESTS="${EXMENT_TESTS:-vendor/exceedone/exment/tests}"
OUT=storage/logs/all-features
DC="docker compose -f docker-compose.yml"
$DC exec -T php bash -c "mkdir -p $OUT && rm -f $OUT/*.xml $OUT/*.txt" || exit 1
$DC cp scripts/all-features.php php:/var/www/exment/$OUT.php || exit 1

for suite in $SUITES; do
    echo "===== $suite: a new database, every feature on"
    $DC exec -T php php artisan exment:inittest --yes >/dev/null || { echo "inittest failed"; exit 1; }
    $DC exec -T -e EXMENT_FEATURES_LOCKED= php php $OUT.php enable "$EXCEPT" | tee "exment-boilerplate/$OUT/features-$suite.txt" | tail -1
    PCOV="-d pcov.enabled=0"
    $DC exec -T -e COMPOSER_PROCESS_TIMEOUT=0 -e EXMENT_FEATURES_LOCKED= php \
        php $PCOV -d memory_limit=6144M vendor/bin/phpunit "$TESTS/$suite" --no-coverage \
        --log-junit "$OUT/$suite.xml" ${FILTER:+--filter "$FILTER"} | tail -4
done

# the failed tests (failure or error), from the JUnit logs
$DC exec -T php php -r '
$out = []; $n = 0;
foreach (glob($argv[1] . "/*.xml") as $file) {
    $xml = @simplexml_load_file($file);
    if ($xml === false) { $out[] = "== " . basename($file) . ": cannot be read (the run stopped?)"; continue; }
    $suite = basename($file, ".xml");
    foreach ($xml->xpath("//testcase[failure or error]") as $case) {
        $node = isset($case->failure) ? $case->failure : $case->error;
        $first = strtok(trim((string) $node), "\n");
        $out[] = $suite . "\t" . $case["class"] . "::" . $case["name"] . "\t" . substr((string) $first, 0, 200);
        $n++;
    }
}
$out[] = $n . " failed";
file_put_contents($argv[1] . "/failed.txt", implode(PHP_EOL, $out) . PHP_EOL);
echo implode(PHP_EOL, $out), PHP_EOL;
' "$OUT"
echo "The list: exment-boilerplate/$OUT/failed.txt (the features of each run: features-<suite>.txt)"
