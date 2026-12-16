#!/bin/bash
# Railway entrypoint for ChurchCRM: prepares the volume, checks the variables and the
# database, lets the official image's entrypoint write Include/Config.php from the
# variables, installs (or upgrades) the schema from the command line before Apache opens,
# then serves. Anything that would crash-loop or open an unprotected site shows a page
# saying what to fix instead, and the deploy stays up.
set -uo pipefail
log() { echo "railway: $*"; }
notice() { exec railway-notice "$@"; }
# Values shown on the page are escaped for HTML.
esc() { printf '%s' "$1" | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g'; }
as_www() { setpriv --reuid=33 --regid=33 --clear-groups "$@"; }

app=/var/www/html
data=/var/lib/churchcrm

# Railway flattens the image layers, which brings back the mpm_event links the PHP image
# deleted, and Apache then refuses to start: "AH00534: More than one MPM loaded".
rm -f /etc/apache2/mods-enabled/mpm_event.* /etc/apache2/mods-enabled/mpm_worker.*

case "${PORT:-}" in
'' | *[!0-9]*) export PORT=8080 ;;
esac
sed -i "s/^Listen .*/Listen $PORT/" /etc/apache2/ports.conf
sed -i "s/<VirtualHost \*:[0-9]*>/<VirtualHost *:$PORT>/" /etc/apache2/sites-available/000-default.conf

if [ -n "${RAILWAY_ENVIRONMENT:-}" ] && [ "${VOLUME_CHECK:-true}" != false ] \
	&& ! awk -v d="$data" '$2 == d { found = 1 } END { exit !found }' /proc/self/mounts; then
	notice "Attach a volume at $data" "ChurchCRM keeps photos, the church logo and letterhead, the giving-statement signature and community plugins in <code>$data</code>, and this service has no volume there, so they would be lost at the next redeploy. Right-click the service on the Railway canvas, choose <b>Attach volume</b>, set the mount path to <code>$data</code>, and redeploy. (<code>VOLUME_CHECK=false</code> skips this check.)"
fi

for v in CHURCHCRM_DB_HOST CHURCHCRM_DB_USER CHURCHCRM_DB_PASSWORD CHURCHCRM_DB_NAME; do
	if [ -z "${!v:-}" ]; then
		notice "Connect the database" "The service variable <b>$v</b> is empty. The template wires <code>CHURCHCRM_DB_HOST</code>, <code>CHURCHCRM_DB_USER</code>, <code>CHURCHCRM_DB_PASSWORD</code> and <code>CHURCHCRM_DB_NAME</code> to its MariaDB service (<code>\${{MariaDB.MARIADB_PASSWORD}}</code> and so on). Set them back and redeploy."
	fi
done
port=${CHURCHCRM_DB_PORT:-3306}
[ -n "$port" ] || port=3306
if ! [[ $port =~ ^[0-9]{1,5}$ ]]; then
	notice "Fix CHURCHCRM_DB_PORT" "The service variable <b>CHURCHCRM_DB_PORT</b> (<code>$(esc "$port")</code>) is not a port number. Leave it at 3306 for the bundled MariaDB and redeploy."
fi
export CHURCHCRM_DB_PORT=$port

# ChurchCRM builds links from its URL, which must end in a slash; this template serves it at
# the root of the domain.
url=${CHURCHCRM_URL:-}
[[ $url =~ ^https://[A-Za-z0-9.-]+(:[0-9]+)?$ ]] && url="$url/"
if ! [[ $url =~ ^https://[A-Za-z0-9.-]+\.[A-Za-z0-9-]+(:[0-9]+)?/$ ]]; then
	notice "Fix CHURCHCRM_URL" "The service variable <b>CHURCHCRM_URL</b> (<code>$(esc "$url")</code>) must be the site's public HTTPS address, like <code>https://crm.example.org/</code>. The template sets it to <code>https://\${{RAILWAY_PUBLIC_DOMAIN}}/</code>; for a custom domain, enter that domain instead. Set it and redeploy."
fi
export CHURCHCRM_URL=$url

# The volume holds the whole Images folder (person and family photos, the church logo and
# letterhead, the giving-statement signature) and the community plugins. What the image
# ships there (bundled logos, access rules that keep photos private) is refreshed on every
# boot, and uploads are left alone.
mkdir -p "$data/Images" "$data/plugins"
cp -a /usr/local/share/churchcrm-images/. "$data/Images/"
cp -a /usr/local/share/churchcrm-plugins/. "$data/plugins/"
chown 33:33 "$data"
chmod 750 "$data"
chown -R 33:33 "$data/Images" "$data/plugins"
for pair in "Images:$data/Images" "plugins/community:$data/plugins"; do
	link="$app/${pair%%:*}"
	if [ ! -L "$link" ]; then
		rm -rf "$link"
		ln -s "${pair#*:}" "$link"
	fi
done

# On a fresh deploy MariaDB may still be initializing: show a page meanwhile. Credentials
# the server refuses get a page that stays until the variables are fixed.
pid=
for i in $(seq 100000); do
	out=$(php /usr/local/share/railway/db.php check 2>&1)
	rc=$?
	[ $rc = 0 ] && break
	if [ $rc = 2 ]; then
		[ -n "$pid" ] && kill "$pid" 2>/dev/null && wait "$pid" 2>/dev/null
		notice "The database refused the credentials" "MariaDB at <code>$(esc "$CHURCHCRM_DB_HOST")</code> answered: <code>$(esc "$out")</code>. Check <b>CHURCHCRM_DB_USER</b>, <b>CHURCHCRM_DB_PASSWORD</b> and <b>CHURCHCRM_DB_NAME</b> against the MariaDB service's variables (the template wires them as <code>\${{MariaDB.MARIADB_PASSWORD}}</code> and so on), then redeploy."
	fi
	if [ "$i" = 1 ] || [ $((i % 20)) = 0 ]; then log "waiting for the database at $CHURCHCRM_DB_HOST: $out"; fi
	if [ -z "$pid" ] && [ "$i" -ge 3 ]; then
		railway-notice "Waiting for the database" "ChurchCRM is waiting for MariaDB at <code>$(esc "$CHURCHCRM_DB_HOST")</code> (<code>$(esc "$out")</code>). On a first deploy this takes a minute; if it lasts, check that the MariaDB service is running. This page reloads itself.<script>setTimeout(()=>location.reload(),15000)</script>" &
		pid=$!
	fi
	if [ "$i" -lt 60 ]; then sleep 5; else sleep 30; fi
done
if [ -n "$pid" ]; then
	kill "$pid" 2>/dev/null
	wait "$pid" 2>/dev/null
	# The placeholder must have let go of the port before Apache binds it.
	sleep 1
fi

if [ "$out" = empty ]; then
	# The schema install gives the Admin account this password; without a usable one it
	# would keep the published default "changeme".
	pass=${CHURCHCRM_ADMIN_PASSWORD:-}
	if [ ${#pass} -lt 12 ] || [ "$pass" = changeme ]; then
		notice "Set CHURCHCRM_ADMIN_PASSWORD" "The service variable <b>CHURCHCRM_ADMIN_PASSWORD</b> is empty or shorter than 12 characters. It becomes the password of the <code>Admin</code> account when ChurchCRM installs its database, instead of the published default. Set a long one (the template generates one) and redeploy."
	fi
	log "first boot: installing the ChurchCRM database"
fi

# The image's entrypoint writes Include/Config.php from the CHURCHCRM_DB_* variables and
# CHURCHCRM_URL (so a changed database password follows on the next deploy); with the
# command "true" it then exits.
if ! out=$(churchcrm-entrypoint true 2>&1); then
	notice "Could not write the configuration" "The image's entrypoint stopped: <code>$(esc "$out")</code>. Check the CHURCHCRM_* variables and redeploy."
fi

if ! out=$(cd "$app" && as_www php /usr/local/share/railway/bootstrap.php 2>&1); then
	echo "$out"
	notice "The database could not be prepared" "ChurchCRM's install or upgrade of its database stopped: <code>$(esc "$(printf '%s' "$out" | tail -n 3)")</code>. The deploy logs have the details. Fix the cause and redeploy."
fi
log "$out"

php /usr/local/share/railway/db.php admin
case $? in
0) ;;
4) notice "The Admin account still has the default password" "The <code>Admin</code> account signs in with <code>changeme</code>, the default published in ChurchCRM's documentation, so ChurchCRM was not opened. This happens when the database was installed without <b>CHURCHCRM_ADMIN_PASSWORD</b>. Install into an empty database with the variable set, or reset that account's password from another administrator account." ;;
*) notice "No Admin account" "The database has no <code>Admin</code> account (person 1). Check the database variables and the deploy logs, then redeploy." ;;
esac

# Prefork runs one process per concurrent request. Budget 64 MB a worker after 192 MB for
# Apache and OPcache, sized from the plan's memory limit (Railway sets the cgroup limit to
# it), never from the host's CPU count.
mem=$(cat /sys/fs/cgroup/memory.max 2>/dev/null || echo max)
[ "$mem" = max ] && mem=$((8 << 30))
workers=$(((mem / 1048576 - 192) / 64))
workers=${CHURCHCRM_APACHE_WORKERS:-$((workers < 3 ? 3 : workers > 48 ? 48 : workers))}
printf '<IfModule mpm_prefork_module>\n\tMaxRequestWorkers %s\n\tServerLimit %s\n\tStartServers 2\n\tMinSpareServers 1\n\tMaxSpareServers 3\n\tMaxConnectionsPerChild 500\n</IfModule>\n' "$workers" "$workers" \
	>/etc/apache2/conf-enabled/zz-workers.conf

child=
timer=
trap '[ -n "$timer" ] && kill "$timer" 2>/dev/null; [ -n "$child" ] && kill -TERM "$child" 2>/dev/null; wait "$child"; exit 0' TERM INT
docker-php-entrypoint apache2-foreground &
child=$!
log "ChurchCRM is up; Apache with up to $workers workers"

# ChurchCRM's scheduled jobs (reminders, queued email, retention), hourly as upstream
# recommends; page loads also run them when this is late.
(
	while sleep 3600; do
		(cd "$app" && as_www php cli/timerjobs.php >/dev/null) || log "timer jobs reported a failure"
	done
) &
timer=$!

wait "$child"
rc=$?
kill "$timer" 2>/dev/null
log "Apache stopped (exit $rc)"
exit 1
