#!/usr/bin/env bash
# Rsync código para EC2 sem copiar segredos locais (.env, credenciais).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REMOTE="${REMOTE:-ec2-user@3.218.194.130}"
REMOTE_DIR="${REMOTE_DIR:-/opt/atende-ai}"
SSH_KEY="${SSH_KEY:-$HOME/Downloads/atendeai.pem}"
RSYNC_SSH="ssh -i $SSH_KEY"

RSYNC_EXCLUDES=(
  --exclude '.git/'
  --exclude '**/__pycache__/'
  --exclude '**/.pytest_cache/'
  --exclude '**/.venv/'
  --exclude '**/node_modules/'
  --exclude '.env'
  --exclude '.env.local'
  --exclude '.env.production'
  --exclude '.env.development'
  --exclude '.env.*.local'
  --exclude '**/.env'
  --exclude '**/.env.local'
  --exclude '**/.env.production'
  --exclude '**/.env.development'
  --exclude '**/credentials.json'
  --exclude '**/*-credentials*.json'
  --exclude '**/*.pem'
  --exclude '**/*.key'
  --exclude 'admin-panel/build/'
)

usage() {
  echo "Usage: $0 backend-api|whatsapp-gateway|admin-web" >&2
  exit 1
}

target="${1:-}"
if [[ -z "$target" ]]; then
  usage
fi

echo "rsync_production: publishing $target from HEAD (clean worktree)"

WORK="$(mktemp -d)"
cleanup() {
  git -C "$ROOT" worktree remove --force "$WORK" >/dev/null 2>&1 || rm -rf "$WORK"
}
trap cleanup EXIT
git -C "$ROOT" worktree add --detach "$WORK" HEAD >/dev/null

case "$target" in
  backend-api)
    rsync -avz "${RSYNC_EXCLUDES[@]}" -e "$RSYNC_SSH" \
      "$WORK/backend-api/" "$REMOTE:$REMOTE_DIR/backend-api/"
    ;;
  whatsapp-gateway)
    rsync -avz "${RSYNC_EXCLUDES[@]}" -e "$RSYNC_SSH" \
      "$WORK/whatsapp-gateway/" "$REMOTE:$REMOTE_DIR/whatsapp-gateway/"
    ;;
  admin-web)
    API_BASE_URL="${API_BASE_URL:-https://api.meuatendeai.com.br}" \
      "$WORK/scripts/build_admin_web.sh"

    # Review every --delete removal before touching production.
    PREVIEW="$WORK/rsync-admin-web-preview.txt"
    rsync -avzn --delete --itemize-changes -e "$RSYNC_SSH" \
      "$WORK/admin-panel/build/web/" "$REMOTE:$REMOTE_DIR/admin-panel/build/web/" >"$PREVIEW"
    echo "rsync --delete removals (reviewed):"
    awk '/\*deleting[[:space:]]+/ {sub(/^.*\*deleting[[:space:]]+/, ""); print}' "$PREVIEW"
    while IFS= read -r removed; do
      case "$removed" in
        favicon.png|manifest.json|pwa_bridge.js|pwa_service_worker.js|flutter_service_worker.js|brand/atende-ai-mark-v3.png|icons/Icon-192.png|icons/Icon-512.png|icons/Icon-maskable-192.png|icons/Icon-maskable-512.png|icons/apple-touch-icon-180.png|icons/favicon-48.png|terms.html|privacy.html)
          echo "refusing to delete required production asset: $removed" >&2; exit 1 ;;
      esac
    done < <(awk '/\*deleting[[:space:]]+/ {sub(/^.*\*deleting[[:space:]]+/, ""); print}' "$PREVIEW")

    # Create and verify a remote rollback archive before publishing.
    BACKUP_DIR="$REMOTE_DIR/backups/admin-web"
    BACKUP_NAME="admin-web-$(date -u +%Y%m%dT%H%M%SZ).tgz"
    ssh -i "$SSH_KEY" "$REMOTE" \
      "mkdir -p '$BACKUP_DIR' && tar -czf '$BACKUP_DIR/$BACKUP_NAME' -C '$REMOTE_DIR/admin-panel/build' web && tar -tzf '$BACKUP_DIR/$BACKUP_NAME' >/dev/null"
    echo "Rollback prepared: $BACKUP_DIR/$BACKUP_NAME"
    rsync -avz --delete -e "$RSYNC_SSH" \
      "$WORK/admin-panel/build/web/" "$REMOTE:$REMOTE_DIR/admin-panel/build/web/"
    ;;
  *)
    usage
    ;;
esac

echo "rsync_production: $target OK (secrets excluded)"
