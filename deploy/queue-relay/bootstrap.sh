#!/usr/bin/env bash
set -Eeuo pipefail

# Install or activate the private queue relay on a dedicated Ubuntu 24.04 Lightsail
# instance. This script never needs AWS credentials on the host. Stage first, verify the
# authenticated loopback service, then activate TLS after DNS points at the relay.

MODE="${1:-stage}"
SOURCE_DIR="${SOURCE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)/tools/queue-dashboard}"
APP_DIR="${APP_DIR:-/opt/queue-relay/app}"
DATA_DIR="${QUEUE_DIR:-/var/lib/queue-relay/queue}"
SERVICE_USER="${SERVICE_USER:-queue-relay}"
DOMAIN="${QUEUE_DOMAIN:-}"
ENV_DIR="/etc/queue-relay"
ENV_FILE="$ENV_DIR/queue-relay.env"
SERVICE_FILE="/etc/systemd/system/queue-relay.service"
NGINX_FILE="/etc/nginx/sites-available/queue-relay"
ACME_DIR="$ENV_DIR/acme"
MANAGED_CERT="$ACME_DIR/$DOMAIN/cert.pem"
MANAGED_KEY="$ACME_DIR/private/$DOMAIN/key.pem"
LIVE_CERT_DIR="/etc/letsencrypt/live/$DOMAIN"
TLS_COMMAND="/usr/local/sbin/queue-relay-tls"

die() { echo "queue-relay bootstrap: $*" >&2; exit 1; }
[[ "$(id -u)" == "0" ]] || die "run as root (sudo bash deploy/queue-relay/bootstrap.sh stage)"

install_packages() {
  export DEBIAN_FRONTEND=noninteractive
  apt-get update
  apt-get install -y ca-certificates curl gh git nginx nodejs openssl uacme ufw
}

ensure_user() {
  if ! id -u "$SERVICE_USER" >/dev/null 2>&1; then
    useradd --system --home-dir /var/lib/queue-relay --create-home --shell /usr/sbin/nologin "$SERVICE_USER"
  fi
  install -d -o "$SERVICE_USER" -g "$SERVICE_USER" -m 0750 "$APP_DIR" "$DATA_DIR"
  install -d -o root -g root -m 0750 "$ENV_DIR"
}

install_app() {
  [[ -d "$SOURCE_DIR" ]] || die "missing queue dashboard source at $SOURCE_DIR"
  for file in server.mjs action-contract.mjs adapters.mjs control-center.mjs queue-sync.mjs review-inbox.mjs; do
    [[ -f "$SOURCE_DIR/$file" ]] || die "missing queue dashboard file $SOURCE_DIR/$file"
    install -o root -g root -m 0644 "$SOURCE_DIR/$file" "$APP_DIR/$file"
  done
  chown -R "$SERVICE_USER:$SERVICE_USER" "$APP_DIR" "$DATA_DIR"
}

ensure_env() {
  if [[ ! -f "$ENV_FILE" ]]; then
    local token snapshot tmp
    token="$(openssl rand -hex 24)"
    snapshot="$(openssl rand -hex 32)"
    tmp="$(mktemp)"
    umask 077
    {
      printf 'QUEUE_DIR=%s\n' "$DATA_DIR"
      printf 'PORT=4317\n'
      printf 'QUEUE_TOKEN=%s\n' "$token"
      printf 'QUEUE_SNAPSHOT_KEY=%s\n' "$snapshot"
      printf 'QUEUE_OFFLINE=0\n'
    } > "$tmp"
    install -o root -g root -m 0600 "$tmp" "$ENV_FILE"
    rm -f "$tmp"
  fi
  grep -q '^QUEUE_DIR=' "$ENV_FILE" || printf 'QUEUE_DIR=%s\n' "$DATA_DIR" >> "$ENV_FILE"
  grep -q '^PORT=' "$ENV_FILE" || printf 'PORT=4317\n' >> "$ENV_FILE"
  grep -Eq '^QUEUE_TOKEN=.+$' "$ENV_FILE" || printf 'QUEUE_TOKEN=%s\n' "$(openssl rand -hex 24)" >> "$ENV_FILE"
  grep -Eq '^QUEUE_SNAPSHOT_KEY=.+$' "$ENV_FILE" || printf 'QUEUE_SNAPSHOT_KEY=%s\n' "$(openssl rand -hex 32)" >> "$ENV_FILE"
  grep -q '^QUEUE_SYNC_ENABLED=' "$ENV_FILE" || printf 'QUEUE_SYNC_ENABLED=1\n' >> "$ENV_FILE"
  chmod 0600 "$ENV_FILE"
}

install_service() {
  install -o root -g root -m 0644 "$SOURCE_DIR/../../deploy/queue-relay/queue-relay.service" "$SERVICE_FILE"
  sed -i "s|@APP_DIR@|$APP_DIR|g; s|@DATA_DIR@|$DATA_DIR|g; s|@SERVICE_USER@|$SERVICE_USER|g; s|@ENV_FILE@|$ENV_FILE|g" "$SERVICE_FILE"
  systemctl daemon-reload
  systemctl enable queue-relay.service >/dev/null
  systemctl restart queue-relay.service
}

lock_firewall() {
  ufw default deny incoming
  ufw default allow outgoing
  ufw delete allow 22/tcp >/dev/null 2>&1 || true
  ufw delete allow 80/tcp >/dev/null 2>&1 || true
  ufw allow 443/tcp
  ufw deny 22/tcp >/dev/null 2>&1 || true
  ufw deny 80/tcp >/dev/null 2>&1 || true
  ufw --force enable
}

check_loopback() {
  local status
  status="$(curl --silent --show-error --output /dev/null --write-out '%{http_code}' http://127.0.0.1:4317/ || true)"
  [[ "$status" == "401" ]] || die "queue relay did not return 401 on loopback (got $status)"
}

stage() {
  install_packages
  ensure_user
  install_app
  ensure_env
  install_service
  systemctl disable --now nginx >/dev/null 2>&1 || true
  lock_firewall
  check_loopback
  echo "queue-relay staged: authenticated loopback service is healthy; public TLS is not enabled"
}

lock_tls() {
  local label='[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?'
  [[ ${#DOMAIN} -le 253 && "$DOMAIN" =~ ^($label\.)*$label$ ]] || die "QUEUE_DOMAIN must be a hostname"
  exec 9>/run/lock/queue-relay-tls.lock
  flock -n 9 || die "another TLS operation is running"
}

managed_certificate() {
  [[ "$(readlink "$LIVE_CERT_DIR/fullchain.pem" || true)" == "$MANAGED_CERT" &&
     "$(readlink "$LIVE_CERT_DIR/privkey.pem" || true)" == "$MANAGED_KEY" ]]
}

issue_certificate() (
  [[ -f "$MANAGED_KEY" ]] && openssl x509 -in "$MANAGED_CERT" -noout -checkend 2592000 >/dev/null 2>&1 && return 0
  command -v uacme >/dev/null && command -v ualpn >/dev/null || die "install uacme or run stage before requesting a certificate"
  install -d -m 0700 "$ACME_DIR"
  if [[ ! -e "$ACME_DIR/account-ready" ]]; then
    if [[ -n "${CERTBOT_EMAIL:-}" ]]; then
      uacme -c "$ACME_DIR" -y new "$CERTBOT_EMAIL"
    else
      uacme -c "$ACME_DIR" -y new
    fi
    touch "$ACME_DIR/account-ready"
  fi

  [[ ! -S /run/ualpn.sock ]] || die "TLS challenge socket is already in use"
  restart_nginx=false
  challenge_pid=
  restore_https() {
    local status=$?
    trap - EXIT
    if [[ -n "$challenge_pid" ]]; then
      kill "$challenge_pid" 2>/dev/null || true
      wait "$challenge_pid" 2>/dev/null || true
    fi
    if [[ "$restart_nginx" == true ]] && ! systemctl start nginx; then status=1; fi
    exit "$status"
  }
  trap restore_https EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM

  if systemctl is-active --quiet nginx; then
    restart_nginx=true
    systemctl stop nginx
  fi

  # Only the ACME TLS-ALPN challenge needs a public listener, on 443.
  ualpn -4 -b 0.0.0.0@443 -c 127.0.0.1@4443 -P 0 -S 0600 &
  challenge_pid=$!
  for attempt in {1..50}; do
    [[ -S /run/ualpn.sock ]] && break
    kill -0 "$challenge_pid" || die "TLS challenge listener exited"
    sleep 0.1
  done
  [[ -S /run/ualpn.sock ]] || die "TLS challenge listener failed to start"
  uacme -c "$ACME_DIR" -y -f -h /usr/share/uacme/ualpn.sh issue "$DOMAIN"
)

ensure_certificate() {
  local cert="$LIVE_CERT_DIR/fullchain.pem" key="$LIVE_CERT_DIR/privkey.pem"
  local cert_target key_target
  cert_target=$(readlink "$cert" || true)
  key_target=$(readlink "$key" || true)
  if [[ ( ( -e "$cert" || -L "$cert" ) && "$cert_target" != "$MANAGED_CERT" ) ||
        ( ( -e "$key" || -L "$key" ) && "$key_target" != "$MANAGED_KEY" ) ]]; then
    [[ -f "$cert" && -f "$key" && "$cert_target" != "$MANAGED_CERT" && "$key_target" != "$MANAGED_KEY" ]] &&
      openssl x509 -in "$cert" -noout -checkend 0 >/dev/null ||
      die "existing certificate material at $LIVE_CERT_DIR needs attention before activation"
    return 0
  fi

  issue_certificate
  install -d -m 0700 "$LIVE_CERT_DIR"
  ln -sfn "$MANAGED_CERT" "$cert"
  ln -sfn "$MANAGED_KEY" "$key"
}

install_renewal_timer() {
  install -o root -g root -m 0755 "${BASH_SOURCE[0]}" "$TLS_COMMAND"
  cat > /etc/systemd/system/queue-relay-tls-renew.service <<UNIT
[Unit]
Description=Renew the queue relay TLS certificate
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
Environment=QUEUE_DOMAIN=$DOMAIN
ExecStart=$TLS_COMMAND renew
TimeoutStartSec=10min
UNIT
  cat > /etc/systemd/system/queue-relay-tls-renew.timer <<'UNIT'
[Unit]
Description=Check the queue relay TLS certificate daily

[Timer]
OnCalendar=daily
Persistent=true
RandomizedDelaySec=30m

[Install]
WantedBy=timers.target
UNIT
  systemctl daemon-reload
  systemctl enable --now queue-relay-tls-renew.timer
}

renew() {
  lock_tls
  managed_certificate || die "only relay-managed certificates can be renewed by this command"
  issue_certificate
}

activate() {
  lock_tls
  check_loopback
  lock_firewall
  getent ahostsv4 "$DOMAIN" >/dev/null || die "point the domain at the relay's public IPv4 before activating TLS"
  ensure_certificate
  install -o root -g root -m 0644 "$SOURCE_DIR/../../deploy/queue-relay/nginx.conf.template" "$NGINX_FILE"
  sed -i "s|@DOMAIN@|$DOMAIN|g" "$NGINX_FILE"
  ln -sfn "$NGINX_FILE" /etc/nginx/sites-enabled/queue-relay
  rm -f /etc/nginx/sites-enabled/default
  nginx -t
  systemctl enable nginx >/dev/null
  systemctl restart nginx
  local status
  status="$(curl --silent --show-error --output /dev/null --write-out '%{http_code}' --resolve "$DOMAIN:443:127.0.0.1" "https://$DOMAIN/" || true)"
  [[ "$status" == "401" ]] || die "TLS proxy did not return 401 (got $status)"
  if managed_certificate; then install_renewal_timer; fi
  echo "queue-relay active: https://$DOMAIN/ returns 401 until the owner unlocks it"
}

case "$MODE" in
  stage) stage ;;
  activate) activate ;;
  renew) renew ;;
  *) die "usage: $0 stage|activate|renew" ;;
esac
