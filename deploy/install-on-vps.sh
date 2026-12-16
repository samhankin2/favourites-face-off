#!/usr/bin/env bash
#
# One-time install of the Favourites Face-Off on the VPS that already runs the
# biscuit arena. Safe to re-run. It adds a second app next to the first and
# does not touch the arena's service, files, database or Caddy block.
#
#   ssh -i ~/.ssh/biscuit_arena_oracle ubuntu@152.69.178.242 \
#     "curl -fsSL https://raw.githubusercontent.com/samhankin2/favourites-face-off/main/deploy/install-on-vps.sh | sudo bash"
#
# Layout it creates:
#   /opt/favourites-face-off           git checkout (main)
#   /var/lib/favourites-face-off       SQLite database + commit.txt
#   favourites.service                 node on 127.0.0.1:3001, user "favourites"
#   /usr/local/bin/favourites-deploy   what CI runs on every push to main
#   favourites.<ip>.sslip.io           new Caddy site block -> 127.0.0.1:3001
#
set -euo pipefail

REPO="https://github.com/samhankin2/favourites-face-off.git"
APP_DIR="/opt/favourites-face-off"
DATA_DIR="/var/lib/favourites-face-off"
SVC_USER="favourites"
PORT=3001
CADDYFILE="/etc/caddy/Caddyfile"
PUBLIC_IP="${PUBLIC_IP:-152.69.178.242}"
HOSTNAME="favourites.${PUBLIC_IP}.sslip.io"

log() { echo "==> $*"; }

[ "$(id -u)" -eq 0 ] || { echo "Run as root (sudo)." >&2; exit 1; }
command -v node >/dev/null || { echo "node is missing — is this the arena VPS?" >&2; exit 1; }
command -v caddy >/dev/null || { echo "caddy is missing — is this the arena VPS?" >&2; exit 1; }
if ss -ltn "( sport = :$PORT )" | grep -q ":$PORT"; then
  systemctl is-active --quiet favourites || { echo "Port $PORT is already taken by something else." >&2; exit 1; }
fi

log "service user and folders"
getent group "$SVC_USER" >/dev/null || groupadd --system "$SVC_USER"
id -u "$SVC_USER" >/dev/null 2>&1 || useradd --system --gid "$SVC_USER" --home "$APP_DIR" --shell /usr/sbin/nologin "$SVC_USER"
mkdir -p "$DATA_DIR"
chown -R "$SVC_USER:$SVC_USER" "$DATA_DIR"

log "code in $APP_DIR"
if [ -d "$APP_DIR/.git" ]; then
  git -C "$APP_DIR" fetch --quiet origin main
  git -C "$APP_DIR" checkout --quiet main
  git -C "$APP_DIR" merge --ff-only --quiet origin/main
else
  git clone --quiet "$REPO" "$APP_DIR"
fi
git -C "$APP_DIR" rev-parse HEAD > "$DATA_DIR/commit.txt"
# root runs git in here (CI deploys); don't let git refuse a dir owned by another user
git config --system --get-all safe.directory | grep -qx "$APP_DIR" || git config --system --add safe.directory "$APP_DIR"

log "systemd service"
install -m 0644 "$APP_DIR/deploy/favourites.service" /etc/systemd/system/favourites.service
systemctl daemon-reload
systemctl enable --quiet favourites
systemctl restart favourites

log "deploy script for CI"
install -m 0755 "$APP_DIR/deploy/favourites-deploy.sh" /usr/local/bin/favourites-deploy

log "local health check"
for i in $(seq 1 15); do
  curl -fsS "http://127.0.0.1:$PORT/api/health" && echo && break
  [ "$i" -eq 15 ] && { journalctl -u favourites -n 30 --no-pager; exit 1; }
  sleep 1
done

log "Caddy site $HOSTNAME"
if grep -q "^$HOSTNAME" "$CADDYFILE"; then
  echo "already present in $CADDYFILE"
else
  cp "$CADDYFILE" "$CADDYFILE.bak-$(date +%Y%m%d-%H%M%S)"
  {
    echo
    sed -n '/^favourites\./,$p' "$APP_DIR/deploy/Caddyfile" | sed "s/^favourites\.[^ ]*/$HOSTNAME/"
  } >> "$CADDYFILE"
  caddy validate --config "$CADDYFILE" --adapter caddyfile
  systemctl reload caddy
fi

log "waiting for the HTTPS certificate (up to 2 min)"
for i in $(seq 1 24); do
  if curl -fsS "https://$HOSTNAME/api/health" >/dev/null 2>&1; then
    curl -fsS "https://$HOSTNAME/api/health"; echo
    echo "Done: https://$HOSTNAME is live. The biscuit arena is untouched:"
    curl -fsS http://127.0.0.1:3000/api/health || true; echo
    exit 0
  fi
  sleep 5
done
echo "Service is up locally, but https://$HOSTNAME isn't answering yet." >&2
echo "Check: journalctl -u caddy -n 50 --no-pager" >&2
exit 1
