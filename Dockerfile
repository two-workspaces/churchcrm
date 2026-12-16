# The official ChurchCRM image (PHP 8.5, Apache on 8080), pinned to a release. Its own
# entrypoint writes Include/Config.php from the CHURCHCRM_DB_* and CHURCHCRM_URL variables
# on every start, so the /setup wizard is never offered, and the schema install gives the
# Admin account CHURCHCRM_ADMIN_PASSWORD instead of the default "changeme". The wrapper adds
# what Railway needs: one volume for photos, logos and plugins, the schema installed before
# Apache opens, Apache behind Railway's TLS edge, a page that says what to fix instead of a
# crash loop, and Apache sized from the plan's memory.
FROM churchcrm/crm:7.9.0-php8-apache

# Railway mounts volumes owned by root: the entrypoint starts as root to prepare the volume,
# and Apache drops its workers to www-data as usual.
USER root

# Copies of what the image ships in the two folders that move onto the volume, so every
# boot can refresh them there (access rules, bundled logos) without touching uploads.
RUN set -eux; \
	a2enmod remoteip headers >/dev/null; \
	cp -a /var/www/html/Images /usr/local/share/churchcrm-images; \
	cp -a /var/www/html/plugins/community /usr/local/share/churchcrm-plugins; \
	mkdir -p /usr/local/share/railway; \
	echo ok > /usr/local/share/railway/healthz

COPY railway/apache.conf /etc/apache2/conf-enabled/zz-railway.conf
COPY railway/db.php railway/bootstrap.php railway/notice.php /usr/local/share/railway/
COPY --chmod=0755 railway/railway-notice /usr/local/bin/railway-notice
COPY --chmod=0755 railway-entrypoint.sh /usr/local/bin/railway-entrypoint
ENTRYPOINT ["railway-entrypoint"]
CMD []
# The PHP image stops Apache with SIGWINCH; the entrypoint handles SIGTERM, which is also
# what Railway sends.
STOPSIGNAL SIGTERM
