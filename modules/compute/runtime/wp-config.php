<?php
require_once '/opt/school/common.php';
$login = school_login();
define('DB_USER', $login['username']);
define('DB_PASSWORD', $login['password']);
unset($login);
define('DB_HOST', getenv('DB_HOST'));
define('DB_NAME', getenv('DB_NAME'));
define('DB_CHARSET', 'utf8mb4');
define('DB_COLLATE', '');
define('MYSQL_CLIENT_FLAGS', MYSQLI_CLIENT_SSL);
$table_prefix = 'wp_';

$seed = trim(file_get_contents('/run/school/seed'));
if (strlen($seed) !== 80) {
    error_log('school: authentication configuration unavailable');
    http_response_code(503);
    exit;
}
foreach (['AUTH', 'SECURE_AUTH', 'LOGGED_IN', 'NONCE'] as $purpose) {
    foreach (['KEY', 'SALT'] as $suffix) {
        $label = $purpose . '_' . $suffix;
        define($label, hash_hmac('sha512', $label, $seed));
    }
}
unset($seed);
define('WP_DEBUG', false);
define('DISALLOW_FILE_MODS', true);
define('FORCE_SSL_ADMIN', true);
if (($_SERVER['HTTP_X_FORWARDED_PROTO'] ?? '') !== 'https') {
    http_response_code(403);
    exit;
}
$_SERVER['HTTPS'] = 'on';
$_SERVER['SERVER_PORT'] = '443';
$_SERVER['HTTP_HOST'] = $_SERVER['SERVER_NAME'] = getenv('SITE_DOMAIN');
define('WP_HOME', 'https://' . getenv('SITE_DOMAIN'));
define('WP_SITEURL', WP_HOME);
if (!defined('ABSPATH')) {
    define('ABSPATH', __DIR__ . '/');
}
require_once ABSPATH . 'wp-settings.php';
