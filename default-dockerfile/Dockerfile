# Default Dockerfile for Nolbir custom-storefront tenants who don't ship
# their own. Multi-stage Next.js standalone build on node:20-alpine.
#
# Used by .github/workflows/build-and-deploy.yml when the customer's repo
# has no Dockerfile and no `dockerfile` workflow input was supplied.
#
# Listens on :3000 (gotcha B1).
# Substitutes NEXT_PUBLIC_* placeholders at container start (gotcha B2).

# ---------- deps stage: install all node_modules from package.json ----------
FROM node:20-alpine AS deps
WORKDIR /app
RUN apk add --no-cache libc6-compat

# Support npm/yarn/pnpm/bun lockfiles. We only copy what's present.
COPY package.json ./
COPY package-lock.json* yarn.lock* pnpm-lock.yaml* bun.lockb* bun.lock* ./

RUN \
  if [ -f bun.lockb ] || [ -f bun.lock ]; then \
    npm install -g bun && bun install --frozen-lockfile; \
  elif [ -f pnpm-lock.yaml ]; then \
    corepack enable && pnpm install --frozen-lockfile; \
  elif [ -f yarn.lock ]; then \
    yarn install --frozen-lockfile; \
  else \
    npm ci; \
  fi

# ---------- build stage: produce the Next.js standalone bundle ----------
FROM node:20-alpine AS build
WORKDIR /app
COPY --from=deps /app/node_modules ./node_modules
COPY . .

# Force placeholders so any NEXT_PUBLIC_* baked in at build time is a
# value docker-entrypoint.sh can substitute at boot. Real values come
# from environment at container start.
ENV NEXT_PUBLIC_MEDUSA_BACKEND_URL=nolbir-base-url-placeholder.invalid
ENV NEXT_PUBLIC_MEDUSA_PUBLISHABLE_KEY=__NOLBIR_PUB_KEY__
ENV NEXT_TELEMETRY_DISABLED=1

RUN \
  if [ -f bun.lockb ] || [ -f bun.lock ]; then \
    npm install -g bun && bun run build; \
  elif [ -f pnpm-lock.yaml ]; then \
    corepack enable && pnpm run build; \
  elif [ -f yarn.lock ]; then \
    yarn build; \
  else \
    npm run build; \
  fi

# ---------- runner stage: minimal image that runs the standalone server ----------
FROM node:20-alpine AS runner
WORKDIR /app

ENV NODE_ENV=production
ENV NEXT_TELEMETRY_DISABLED=1
ENV PORT=3000
ENV HOSTNAME=0.0.0.0

RUN addgroup -g 1001 -S nodejs && adduser -S nextjs -u 1001

# Copy the Next.js standalone output (server.js + minimal node_modules).
# If the customer hasn't enabled `output: 'standalone'` in next.config.js,
# this will fail at build time — document in README.customer.md.
COPY --from=build --chown=nextjs:nodejs /app/.next/standalone ./
COPY --from=build --chown=nextjs:nodejs /app/.next/static ./.next/static
COPY --from=build --chown=nextjs:nodejs /app/public* ./public 2>/dev/null || true

# Bring in the boot-time placeholder substitution script.
COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
RUN chmod +x /usr/local/bin/docker-entrypoint.sh

USER nextjs
EXPOSE 3000

ENTRYPOINT ["/usr/local/bin/docker-entrypoint.sh"]
CMD ["node", "server.js"]
