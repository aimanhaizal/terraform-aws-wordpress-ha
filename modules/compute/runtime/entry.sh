#!/bin/bash
set -euo pipefail
cd /var/www/html
test "$(id -u www-data):$(id -g www-data)" = 33:33
test -f wp-content/.school-ready
# Bypass the image copy/chown routine. Keep the mounted directory untouched.
shopt -s dotglob
for item in /usr/src/wordpress/*; do
  [[ "$item" == /usr/src/wordpress/wp-content ]] || cp -a "$item" .
done
cp /opt/school/{wp-config.php,ready.php} .
# Inject the verified mysqli initializer on every connection, including reconnects.
db=wp-includes/class-wpdb.php
test "$(grep -Fc '$this->dbh = mysqli_init();' "$db")" -eq 1
sed -i 's/[$]this->dbh = mysqli_init();/$this->dbh = school_mysql();/' "$db"
grep -Fq '$this->dbh = school_mysql();' "$db"
php -l "$db" >/dev/null
php -l wp-config.php >/dev/null
php -l ready.php >/dev/null
php -l /opt/school/common.php >/dev/null
printf 'display_errors=Off\nlog_errors=Off\nzend.exception_ignore_args=On\n' >/usr/local/etc/php/conf.d/school.ini
a2enmod headers >/dev/null
cat >/etc/apache2/conf-enabled/school.conf <<'CONF'
RequestHeader unset X-School-Origin early
RequestHeader unset X-Forwarded-Host early
<LocationMatch "^/wp-content/[.]school-">
  Require all denied
</LocationMatch>
<LocationMatch "^/wp-admin/(install|setup-config)\.php">
  Require all denied
</LocationMatch>
<Directory "/var/www/html/wp-content/uploads">
  <FilesMatch "(?i)\.php">
    Require all denied
  </FilesMatch>
</Directory>
CONF
# Avoid request URLs and query strings in container access logs.
sed -i 's/^[[:space:]]*CustomLog .*/CustomLog \/dev\/null common/' /etc/apache2/sites-available/000-default.conf
for attempt in {1..30}; do
  if php ready.php >/dev/null; then
    exec apache2-foreground
  fi
  sleep 10
done
exit 1
