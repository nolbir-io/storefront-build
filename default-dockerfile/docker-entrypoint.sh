#!/bin/sh
# Substitute NEXT_PUBLIC_* placeholders at container start (gotcha B2).
#
# Why this exists: NEXT_PUBLIC_* values get inlined into the client bundle
# at `next build`. We can't bake them in because they vary per tenant —
# instead we build with placeholder strings and rewrite the on-disk JS
# files when the container starts, using values supplied via env.
#
# Replacements (caller's docker-compose / cloud-init env):
#   __NOLBIR_PUB_KEY__              → $NEXT_PUBLIC_MEDUSA_PUBLISHABLE_KEY
#   nolbir-base-url-placeholder.invalid → $NEXT_PUBLIC_MEDUSA_BACKEND_URL
#
# We touch only files under .next/ so we don't disturb assets. Idempotent
# but designed to run once per container boot — re-running after a real
# value has been written is a no-op.

set -eu

PUB_KEY="${NEXT_PUBLIC_MEDUSA_PUBLISHABLE_KEY:-}"
BASE_URL="${NEXT_PUBLIC_MEDUSA_BACKEND_URL:-}"

if [ -z "$PUB_KEY" ]; then
  echo "[entrypoint] WARNING: NEXT_PUBLIC_MEDUSA_PUBLISHABLE_KEY is empty; placeholder __NOLBIR_PUB_KEY__ will remain." >&2
fi
if [ -z "$BASE_URL" ]; then
  echo "[entrypoint] WARNING: NEXT_PUBLIC_MEDUSA_BACKEND_URL is empty; placeholder will remain." >&2
fi

# Use a temp file to avoid partial-write races. find -print0 + xargs -0
# handles paths with spaces/newlines defensively.
if [ -d ./.next ]; then
  find ./.next -type f \( -name '*.js' -o -name '*.json' -o -name '*.html' -o -name '*.txt' \) -print0 2>/dev/null | \
    xargs -0 -I {} sh -c '
      f="$1"
      if grep -q -e "__NOLBIR_PUB_KEY__" -e "nolbir-base-url-placeholder.invalid" "$f" 2>/dev/null; then
        tmp="$f.tmp.$$"
        sed \
          -e "s|__NOLBIR_PUB_KEY__|${PUB_KEY:-__NOLBIR_PUB_KEY__}|g" \
          -e "s|nolbir-base-url-placeholder.invalid|${BASE_URL:-nolbir-base-url-placeholder.invalid}|g" \
          "$f" > "$tmp" && mv "$tmp" "$f"
      fi
    ' _ {}
fi

exec "$@"
