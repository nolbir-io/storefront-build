# Deploying your Nolbir storefront from your own GitHub repo

Add 6 lines of YAML to your repo and `git push`. The platform handles
the build + deploy.

## One-time setup (≈ 5 min)

You'll do this once, then forget it exists.

### 1. Add two repo secrets

In your GitHub repo → **Settings** → **Secrets and variables** → **Actions** → **New repository secret**:

| Secret name | Value | Where to get it |
|---|---|---|
| `NOLBIR_DEVOPS_API_KEY` | `ndv_<your-slug>_<32 hex>` | From your Nolbir contact (`nolbir storefront connect <slug>`). Shown ONCE. |
| `NOLBIR_GHCR_TOKEN` | shared write token for `nolbir-io`'s container registry | From your Nolbir contact. Same value for every Nolbir tenant. |

### 2. Add the workflow file

Create `.github/workflows/deploy.yml` in your repo:

```yaml
on:
  push:
    branches: [main]
jobs:
  deploy:
    uses: nolbir-io/storefront-build/.github/workflows/build-and-deploy.yml@v1
    secrets:
      NOLBIR_DEVOPS_API_KEY: ${{ secrets.NOLBIR_DEVOPS_API_KEY }}
      NOLBIR_GHCR_TOKEN: ${{ secrets.NOLBIR_GHCR_TOKEN }}
```

### 3. Push

```bash
git add .github/workflows/deploy.yml
git commit -m "wire up Nolbir auto-deploy"
git push
```

That's it. ~2 minutes after the push lands you'll see a green check on
the commit and your site is live at `https://<your-slug>.nolbir.market`.

## How it works

1. You push to `main`.
2. GitHub Actions runs the reusable workflow on a free GitHub-hosted runner.
3. The workflow builds your storefront (your `Dockerfile` if you have one;
   otherwise our default Next.js Dockerfile).
4. It pushes the image to `ghcr.io/nolbir-io/storefront-<your-slug>:<sha>`.
5. It calls our control plane with a per-deploy nonce + a GitHub-signed
   OIDC token (so even a leaked `NOLBIR_DEVOPS_API_KEY` is useless without
   also being inside a workflow run on YOUR repo).
6. The control plane SSHes to your VPS, swaps the image, recreates the
   storefront container, runs a healthcheck.
7. The GitHub commit gets a green ✓ (or red ✗ with a logs link on failure).

## Optional inputs

If the defaults don't fit, expand the `with:` block:

```yaml
jobs:
  deploy:
    uses: nolbir-io/storefront-build/.github/workflows/build-and-deploy.yml@v1
    with:
      branch: production               # default: main
      dockerfile: docker/storefront.Dockerfile  # default: ./Dockerfile or ours
      build_args: '{"FOO":"bar"}'      # default: none
      max_image_size_bytes: "3221225472"  # 3 GiB; default: 2 GiB
    secrets:
      NOLBIR_DEVOPS_API_KEY: ${{ secrets.NOLBIR_DEVOPS_API_KEY }}
      NOLBIR_GHCR_TOKEN: ${{ secrets.NOLBIR_GHCR_TOKEN }}
```

## If you bring your own Dockerfile

Three requirements (mostly the Next.js standard playbook):

1. **Listen on `:3000`.** Our docker-compose maps that port; anything else
   won't be reachable.
2. **`output: 'standalone'`** in `next.config.js` so the build emits the
   minimal runtime bundle.
3. **Keep `NEXT_PUBLIC_*` as placeholders at build time.** Use
   `nolbir-base-url-placeholder.invalid` for the backend URL and
   `__NOLBIR_PUB_KEY__` for the publishable key. We substitute the real
   values at container start. (Why: those values vary per tenant; baking
   them at build time would mean rebuilding for every config change.)

A starter `docker-entrypoint.sh` you can `COPY` into your image lives in
[`default-dockerfile/docker-entrypoint.sh`](./default-dockerfile/docker-entrypoint.sh)
in this repo.

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| Workflow fails at "Parse tenant slug" | `NOLBIR_DEVOPS_API_KEY` secret missing or malformed. Re-paste from your Nolbir contact. |
| Workflow fails at "Log in to GHCR" | `NOLBIR_GHCR_TOKEN` missing or expired. Ask your Nolbir contact for the current value. |
| Workflow fails at "Enforce image size cap" | Image larger than 2 GiB. Either prune your Dockerfile or pass `with: max_image_size_bytes: "3221225472"`. |
| `POST /api/v2/storefront/deploy` returns 401 | Token doesn't match the tenant slug it was issued for, or the OIDC `audience` was rejected. |
| Returns 403 with `wrong_repo` | The OIDC payload's `repository` claim doesn't match `storefront_repo_url` on your tenant row. Talk to your Nolbir contact — they need to update the URL. |
| Returns 429 | You've deployed >60 times in the last hour. Wait. |
| Returns 409 with the same `deploy_id` | A retry of an already-processed request. Treated as success. |
| Returns 409 with `lock timeout` | Another deploy was in progress for >60s. Push again to retry. |

## What we don't do (yet)

- PR previews
- Staging vs production environments
- Build-time secrets (other than `NOLBIR_*`)
- Multi-region

These are on the roadmap; if you need one urgently, talk to your Nolbir
contact.

## When we ship breaking changes

You're pinned to `@v1`. We never break `@v1`. If we ship `@v2`, you
opt in by editing one line. Old majors get a 6-month sunset notice.
