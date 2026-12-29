#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

HOST="${DEPLOY_HOST:-pixie}"
APP_DIR="${DEPLOY_DIR:-shelf}"
PORT="${DEPLOY_PORT:-3100}"
ORIGIN="${DEPLOY_ORIGIN:-https://pixie.koala-caiman.ts.net:8443}"
SHA="$(git rev-parse --short HEAD 2>/dev/null || date +%Y%m%d%H%M%S)"
STAMP="$(date +%Y%m%d-%H%M%S)"

echo "==> Syncing shelf-rain ($SHA) to $HOST:~/$APP_DIR/src ..."
rsync -az --delete \
  --exclude '.git' \
  --exclude '.blood' \
  --exclude 'rain.db' \
  --exclude 'rain.db-wal' \
  --exclude 'rain.db-shm' \
  --exclude 'rain-app' \
  ./ "$HOST:~/$APP_DIR/src/"

echo "==> Building, migrating, and activating release $SHA on $HOST ..."
ssh "$HOST" "set -euo pipefail
export PATH=\"\$HOME/.local/bin:\$PATH\"
APP_ROOT=\"\$HOME/$APP_DIR\"
REL=\"\$APP_ROOT/releases/$SHA-$STAMP\"
mkdir -p \"\$REL\" \"\$APP_ROOT/data\" \"\$APP_ROOT/backups\" \"\$HOME/.config/systemd/user\"

# Initialize app.env once (mode 0600)
if [ ! -f \"\$APP_ROOT/app.env\" ]; then
  umask 077
  cat > \"\$APP_ROOT/app.env\" <<ENVEOF
RAIN_ENV=production
RAIN_PORT=$PORT
RAIN_ORIGIN=$ORIGIN
RAIN_DB=\$APP_ROOT/data/rain.db
RAIN_REGISTRATION=open
RAIN_QUEUES=maintenance
ENVEOF
  echo '  Created initial app.env (set RAIN_REGISTRATION=invite or closed after creating your account)'
fi

# Build release binary
cd \"\$APP_ROOT/src\"
blood pkg fetch
blood build --frozen --release --opt z -o \"\$REL/rain-app\"
cp -R assets \"\$REL/assets\"
chmod 755 \"\$REL/rain-app\"

# Back up SQLite DB before migration
if [ -f \"\$APP_ROOT/data/rain.db\" ]; then
  cp \"\$APP_ROOT/data/rain.db\" \"\$APP_ROOT/backups/rain-$STAMP.db\"
  ls -t \"\$APP_ROOT/backups\"/rain-*.db 2>/dev/null | tail -n +11 | xargs -r rm -f
fi

# Run migrations against the new binary
set -a; source \"\$APP_ROOT/app.env\"; set +a
\"\$REL/rain-app\" migrate
\"\$REL/rain-app\" ready

# Write user-level systemd units
cat > \"\$HOME/.config/systemd/user/shelf-web.service\" <<UNITEOF
[Unit]
Description=Shelf Rain web server
After=network-online.target

[Service]
Type=simple
WorkingDirectory=\$APP_ROOT/current
EnvironmentFile=\$APP_ROOT/app.env
ExecStartPre=\$APP_ROOT/current/rain-app ready
ExecStart=\$APP_ROOT/current/rain-app serve
Restart=on-failure
RestartSec=3

[Install]
WantedBy=default.target
UNITEOF

cat > \"\$HOME/.config/systemd/user/shelf-worker.service\" <<UNITEOF
[Unit]
Description=Shelf Rain durable jobs worker
After=network-online.target shelf-web.service

[Service]
Type=simple
WorkingDirectory=\$APP_ROOT/current
EnvironmentFile=\$APP_ROOT/app.env
ExecStartPre=\$APP_ROOT/current/rain-app ready
ExecStart=\$APP_ROOT/current/rain-app jobs worker
Restart=on-failure
RestartSec=3

[Install]
WantedBy=default.target
UNITEOF

cat > \"\$HOME/.config/systemd/user/shelf-fetch-worker.service\" <<UNITEOF
[Unit]
Description=Shelf Rain SSRF-safe URL fetch worker
After=network-online.target shelf-web.service

[Service]
Type=simple
WorkingDirectory=\$APP_ROOT/current
EnvironmentFile=\$APP_ROOT/app.env
ExecStartPre=\$APP_ROOT/current/rain-app ready
ExecStart=\$APP_ROOT/current/rain-app fetch-worker
Restart=on-failure
RestartSec=3

[Install]
WantedBy=default.target
UNITEOF

# Save previous symlink target for automatic rollback
PREV=\"\"
if [ -L \"\$APP_ROOT/current\" ]; then
  PREV=\"\$(readlink \"\$APP_ROOT/current\")\"
fi

ln -sfn \"\$REL\" \"\$APP_ROOT/current\"
systemctl --user daemon-reload
systemctl --user enable shelf-web shelf-worker shelf-fetch-worker >/dev/null 2>&1 || true
systemctl --user restart shelf-web shelf-worker shelf-fetch-worker

# Health check with automatic rollback
sleep 1
PROBE_HOST=\"\${RAIN_ORIGIN#https://}\"
PROBE_HOST=\"\${PROBE_HOST#http://}\"
PROBE_HOST=\"\${PROBE_HOST%%/*}\"
if ! curl -fsS -H \"Host: \$PROBE_HOST\" \"http://127.0.0.1:$PORT/_rain/ready\" >/dev/null; then
  echo 'ERROR: readiness probe failed! Rolling back...' >&2
  if [ -n \"\$PREV\" ]; then
    ln -sfn \"\$PREV\" \"\$APP_ROOT/current\"
    systemctl --user restart shelf-web shelf-worker shelf-fetch-worker
  fi
  exit 1
fi

# Keep last 5 releases
ls -dt \"\$APP_ROOT/releases\"/* 2>/dev/null | tail -n +6 | xargs -r rm -rf

echo '==> Live readiness check:'
curl -fsS -H \"Host: \$PROBE_HOST\" \"http://127.0.0.1:$PORT/_rain/ready\"
echo ''
systemctl --user --no-pager status shelf-web shelf-worker shelf-fetch-worker | grep -E 'Loaded:|Active:|Memory:' || true
"
