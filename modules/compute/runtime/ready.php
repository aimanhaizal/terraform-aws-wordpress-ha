<?php
http_response_code(503);
header('Cache-Control: no-store');
try {
    require '/opt/school/common.php';
    $stage = 'shared content or configuration';
    $content = __DIR__ . '/wp-content';
    if (trim(file_get_contents($content . '/.school-ready')) !== 'ready' ||
        !is_writable($content) || !is_readable(__DIR__ . '/wp-settings.php') ||
        strlen(trim(file_get_contents('/run/school/seed'))) !== 80) {
        throw new RuntimeException();
    }
    $stage = 'application login file';
    $login = school_login();
    $stage = 'database TLS or authentication';
    $db = school_mysql();
    $db->real_connect(getenv('DB_HOST'), $login['username'], $login['password'],
        getenv('DB_NAME'), 3306, null, MYSQLI_CLIENT_SSL);
    $stage = 'database cipher or WordPress schema';
    $cipher = $db->query("SHOW SESSION STATUS LIKE 'Ssl_cipher'")->fetch_row();
    $site = $db->query("SELECT option_value FROM wp_options WHERE option_name='siteurl'")->fetch_row();
    if (empty($cipher[1]) || ($site[0] ?? '') !== 'https://' . getenv('SITE_DOMAIN')) {
        throw new RuntimeException();
    }
    http_response_code(200);
    echo "ready\n";
} catch (Throwable $error) {
    error_log('school: readiness failed at ' . ($stage ?? 'runtime setup'));
    exit(1);
}
