<?php
// Runs ChurchCRM's own bootstrap once from the command line, as www-data, before Apache
// opens: on an empty database it installs the schema (and gives the Admin account
// CHURCHCRM_ADMIN_PASSWORD); on an older one it runs the automatic database upgrade. The
// first visitor then finds a ready site instead of being the request that installs it.
if (PHP_SAPI !== 'cli') {
    exit(1);
}
$_SERVER['SCRIPT_NAME'] = '/index.php';
$_SERVER['REQUEST_URI'] = '/';
$_SERVER['HTTP_HOST'] = parse_url((string) getenv('CHURCHCRM_URL'), PHP_URL_HOST) ?: 'localhost';
chdir('/var/www/html');
try {
    require '/var/www/html/Include/LoadConfigs.php';
} catch (\Throwable $e) {
    fwrite(STDERR, 'ChurchCRM bootstrap failed: ' . $e->getMessage() . "\n");
    exit(1);
}
if (!\ChurchCRM\Bootstrapper::isDBCurrent()) {
    fwrite(STDERR, 'The database is not at this version of ChurchCRM after the automatic upgrade.' . "\n");
    exit(3);
}
echo 'ChurchCRM ' . \ChurchCRM\Utils\VersionUtils::getInstalledVersion() . " database ready\n";
exit(0);
