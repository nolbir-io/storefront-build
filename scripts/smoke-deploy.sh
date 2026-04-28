#!/usr/bin/env bash
# Smoke-test the deploy endpoint without going through GitHub Actions.
#
# Mimics what build-and-deploy.yml does at the wire level: parse slug from
# bearer, build a placeholder image, push to GHCR, generate a nonce, POST
# to the control plane. The OIDC step requires either a real GHA-issued
# token (paste it via $OIDC_TOKEN) or a control-plane started with a stub
# verifier (--no-oidc mode is the control-plane's responsibility).
#
# Usage:
#   NOLBIR_DEVOPS_API_KEY=ndv_acme_... \
#   NOLBIR_GHCR_TOKEN=ghp_... \
#   OIDC_TOKEN=eyJ... \
#   CONTROL_PLANE_URL=http://localhost:3001 \
#   ./smoke-deploy.sh [--no-build]
#
# Flags:
#   --no-build   skip the build/push and reuse an existing tag in $IMAGE
#   --tag <s>    override the SHA tag (default: 'smoke-$timestamp')

set -euo pipefail

NO_BUILD=0
SHA=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-build) NO_BUILD=1; shift ;;
    --tag) SHA="$2"; shift 2 ;;
    *) echo "unknown arg: $1" >&2; exit 2 ;;
  esac
done

: "${NOLBIR_DEVOPS_API_KEY:?need NOLBIR_DEVOPS_API_KEY}"
: "${CONTROL_PLANE_URL:?need CONTROL_PLANE_URL (e.g. http://localhost:3001)}"

if [[ ! "$NOLBIR_DEVOPS_API_KEY" =~ ^ndv_([a-z0-9-]{1,32})_[0-9a-f]{32}$ ]]; then
  echo "NOLBIR_DEVOPS_API_KEY is not in ndv_<slug>_<hex> format" >&2
  exit 1
fi
SLUG="${BASH_REMATCH[1]}"
SHA="${SHA:-smoke-$(date +%s)}"
IMAGE="ghcr.io/nolbir-io/storefront-${SLUG}:${SHA}"

echo "tenant slug: $SLUG"
echo "image:       $IMAGE"
echo "control plane: $CONTROL_PLANE_URL"
echo

if [[ "$NO_BUILD" -eq 0 ]]; then
  : "${NOLBIR_GHCR_TOKEN:?need NOLBIR_GHCR_TOKEN unless --no-build}"
  TMPDIR_BUILD=$(mktemp -d)
  trap 'rm -rf "$TMPDIR_BUILD"' EXIT
  cat > "$TMPDIR_BUILD/Dockerfile" <<'EOF'
FROM busybox:latest
RUN echo "smoke" > /smoke.txt
CMD ["sh", "-c", "echo smoke storefront placeholder; sleep 60"]
EXPOSE 3000
EOF
  echo "[smoke] building tiny placeholder image…"
  docker buildx build --platform linux/amd64 -t "$IMAGE" --output type=docker "$TMPDIR_BUILD" >/dev/null
  echo "[smoke] logging in to GHCR…"
  echo "$NOLBIR_GHCR_TOKEN" | docker login ghcr.io -u nolbir-bot --password-stdin >/dev/null
  echo "[smoke] pushing $IMAGE…"
  docker push "$IMAGE" >/dev/null
fi

NONCE=$(openssl rand -base64 24 | tr -d '\n')
echo "[smoke] nonce: $NONCE"

OIDC_HEADER=()
if [[ -n "${OIDC_TOKEN:-}" ]]; then
  OIDC_HEADER=(-H "x-github-oidc: $OIDC_TOKEN")
else
  echo "[smoke] no OIDC_TOKEN set — control plane must accept (e.g. test-mode)"
fi

BODY=$(jq -n \
  --arg tenant "$SLUG" \
  --arg image "$IMAGE" \
  --arg nonce "$NONCE" \
  '{tenant:$tenant, image:$image, nonce:$nonce}')

echo "[smoke] POST $CONTROL_PLANE_URL/api/v2/storefront/deploy"
echo "request: $BODY"
echo
HTTP=$(curl -sS -o /tmp/smoke.body -w '%{http_code}' \
  -X POST "$CONTROL_PLANE_URL/api/v2/storefront/deploy" \
  -H "authorization: Bearer $NOLBIR_DEVOPS_API_KEY" \
  -H "content-type: application/json" \
  "${OIDC_HEADER[@]}" \
  -d "$BODY")
echo "HTTP $HTTP"
cat /tmp/smoke.body
echo

case "$HTTP" in
  200|409) echo "[smoke] OK"; exit 0 ;;
  *) echo "[smoke] FAILED" >&2; exit 1 ;;
esac
