<?php
/**
 * Turn on every feature of "Feature management", through Exment (Features::definitions() and
 * Features::save(), as the page does), on a disposable database; or only list them.
 *
 * Run in the php container, in /var/www/exment:
 *   php all-features.php list              the features and whether each is used now (reads only)
 *   php all-features.php enable [a,b,...]  turn all on but those named, then list them
 * Used by scripts/test-all-features.sh (make test-all-features).
 */
require getcwd() . '/vendor/autoload.php';
$app = require getcwd() . '/bootstrap/app.php';
$app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();

use Exceedone\Exment\Model\System;
use Exceedone\Exment\Services\Features;

$mode = $argv[1] ?? 'list';
$except = array_values(array_filter(array_map('trim', explode(',', $argv[2] ?? ''))));

$definitions = Features::definitions();
if ($mode === 'enable') {
    $values = [];
    foreach (array_keys($definitions) as $key) {
        $key = strval($key);
        // the menus of the plugins have no "enabled"; features named to be left as they are
        if (str_starts_with($key, Features::PLUGIN_PREFIX) || in_array($key, $except, true)) {
            continue;
        }
        $values[$key] = ['enabled' => true, 'role_groups' => null, 'menu' => true];
    }
    Features::save($values);
    System::clearCache();
    System::clearRequestSession();
    Features::reset();
}

$on = 0;
$rows = [];
foreach (array_keys($definitions) as $key) {
    $key = strval($key);
    if (str_starts_with($key, Features::PLUGIN_PREFIX)) {
        continue;
    }
    $used = Features::enabled($key);
    $on += $used ? 1 : 0;
    // why not: locked (EXMENT_FEATURES_LOCKED, or an AI feature with EXMENT_AI_ENABLE=false),
    // off, requires (the feature it needs is off)
    $rows[] = sprintf('%-40s %s', $key, $used ? 'on' : ('NOT USED: ' . (Features::reason($key) ?? '?') . (in_array($key, $except, true) ? ' (left out)' : '')));
}
echo implode(PHP_EOL, $rows), PHP_EOL;
echo sprintf('%d of %d features used', $on, count($rows)), PHP_EOL;
