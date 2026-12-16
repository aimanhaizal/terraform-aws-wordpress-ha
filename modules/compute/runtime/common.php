<?php
// Emit fixed diagnostics only. Native messages may contain SQL or request data.
register_shutdown_function(static function (): void {
    $last = error_get_last();
    if ($last && in_array($last['type'], [E_ERROR, E_PARSE, E_COMPILE_ERROR, E_USER_ERROR], true)) {
        error_log('school: fatal PHP failure');
    }
});
mysqli_report(MYSQLI_REPORT_ERROR | MYSQLI_REPORT_STRICT);
function school_mysql(): mysqli {
    $db = mysqli_init();
    if (!str_contains(mysqli_get_client_info(), 'mysqlnd') ||
        !$db->options(MYSQLI_OPT_CONNECT_TIMEOUT, 4) ||
        !$db->ssl_set(null, null, '/run/school/ca.pem', null, null) ||
        !$db->options(MYSQLI_OPT_SSL_VERIFY_SERVER_CERT, true)) {
        throw new RuntimeException('Verified MySQL transport unavailable');
    }
    return $db;
}

function school_login(): array {
    $login = json_decode(file_get_contents('/run/school/db'), true, 8, JSON_THROW_ON_ERROR);
    if ($login['username'] !== 'wordpress_app' || empty($login['password'])) {
        throw new RuntimeException('Invalid application login');
    }
    return $login;
}
