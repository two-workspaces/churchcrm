<?php
// Database checks for the Railway entrypoint, with PDO (the image has no mysql client).
//   php db.php check  -> exit 0 connected (prints "installed" or "empty"),
//                        2 credentials or database refused, 3 unreachable
//   php db.php admin  -> exit 0 the Admin account has a password of its own,
//                        4 it still takes the default "changeme", 5 no Admin account
$host = getenv('CHURCHCRM_DB_HOST') ?: '';
$port = getenv('CHURCHCRM_DB_PORT') ?: '3306';
$name = getenv('CHURCHCRM_DB_NAME') ?: '';
$dsn = "mysql:host=$host;port=$port;dbname=$name;charset=utf8mb4";
try {
    $db = new PDO($dsn, getenv('CHURCHCRM_DB_USER') ?: '', getenv('CHURCHCRM_DB_PASSWORD') ?: '', [
        PDO::ATTR_TIMEOUT => 5,
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
    ]);
} catch (PDOException $e) {
    $code = $e->errorInfo[1] ?? 0;
    echo $code ? "$code " . preg_replace('/^SQLSTATE\[\w+\] \[\d+\] /', '', $e->getMessage()) : $e->getMessage(), "\n";
    // 1044/1045: the server answered and refused these credentials; 1049: no such database.
    exit(in_array($code, [1044, 1045, 1049, 1698], true) ? 2 : 3);
}

$mode = $argv[1] ?? '';
if ($mode === 'check') {
    $q = $db->prepare('SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = ? AND table_name = ?');
    $q->execute([$name, 'user_usr']);
    echo $q->fetchColumn() ? "installed\n" : "empty\n";
    exit(0);
}
if ($mode === 'admin') {
    $hash = $db->query('SELECT usr_Password FROM user_usr WHERE usr_per_ID = 1')->fetchColumn();
    if ($hash === false) {
        exit(5);
    }
    exit(password_verify('changeme', (string) $hash) ? 4 : 0);
}
exit(64);
