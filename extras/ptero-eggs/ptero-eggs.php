<?php
// Ajustes de MineOpsDocker en los eggs de Minecraft (idempotente). Reaplicar tras actualizar el panel (su EggSeeder los pisa).
require '/app/vendor/autoload.php'; $app = require '/app/bootstrap/app.php';
$app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();
$secret = trim(@file_get_contents('/tmp/vsecret')); @unlink('/tmp/vsecret');
$online = trim(@file_get_contents('/tmp/vonline')) === 'true'; @unlink('/tmp/vonline');
if (strlen($secret) < 8) { echo "ERROR: sin secreto de Velocity\n"; exit(1); }
$wl = "\n# >>> whitelist-off (mineops): como Aternos, sin whitelist al crear (se puede activar luego con /whitelist on)\n"
    . "cd /mnt/server && { [ -f server.properties ] || printf 'white-list=false\\nenforce-whitelist=false\\n' > server.properties; }\n# <<< whitelist-off\n";
foreach (Pterodactyl\Models\Egg::where('nest_id', 1)->get() as $e) {
  $c = json_decode($e->config_files, true) ?: []; $n = $e->name;
  if (in_array($n, ['Paper', 'Purpur', 'Vanilla Minecraft', 'Fabric'])) {
    $c['server.properties']['parser'] = 'properties';
    $c['server.properties']['find']['online-mode'] = 'false';
    $c['server.properties']['find']['server-ip'] = '';
    $c['eula.txt'] = ['parser' => 'properties', 'find' => ['eula' => 'true']];
    if (strpos($e->script_install, 'whitelist-off (mineops)') === false) $e->script_install = rtrim($e->script_install) . "\n" . $wl;
  }
  if (in_array($n, ['Paper', 'Purpur']))
    $c['config/paper-global.yml'] = ['parser' => 'yaml', 'find' => ['proxies.velocity.enabled' => true,
      'proxies.velocity.online-mode' => $online, 'proxies.velocity.secret' => $secret]];
  if ($n === 'Fabric') {
    $c['config/FabricProxy-Lite.toml'] = ['parser' => 'file', 'find' => ['secret' => 'secret = "' . $secret . '"', 'hackOnlineMode' => 'hackOnlineMode = ' . ($online ? 'true' : 'false')]];
    if (strpos($e->script_install, 'velocity-proxy (mineops)') === false) echo "AVISO: el instalador de Fabric perdió la descarga de FabricProxy-Lite\n";
  }
  $imgs = $e->docker_images;
  $tpl = null; foreach ($imgs as $v) if (preg_match('#^(.*:java_)\d+$#', $v, $m)) { $tpl = $m[1]; break; }
  if ($tpl && !isset($imgs['Java 25'])) $imgs['Java 25'] = $tpl . '25';
  uksort($imgs, fn($a, $b) => (int) filter_var($b, FILTER_SANITIZE_NUMBER_INT) <=> (int) filter_var($a, FILTER_SANITIZE_NUMBER_INT));
  $e->docker_images = $imgs;
  $e->config_files = json_encode($c, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES); $e->save();
  printf("%-22s velocity=%s whitelist-off=%s java=%s\n", $n, isset($c['config/paper-global.yml']) || isset($c['config/FabricProxy-Lite.toml']) ? 'sí' : '-',
    strpos($e->script_install, 'whitelist-off (mineops)') !== false ? 'sí' : '-', array_key_first($imgs));
}
