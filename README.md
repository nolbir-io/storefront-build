# `nolbir-io/storefront-build` (source of truth)

This directory is the **source of truth for the public reusable workflow**
that customers reference from their own GitHub repos as:

```yaml
uses: nolbir-io/storefront-build/.github/workflows/build-and-deploy.yml@v1
```

The directory is laid out the way the public repo will be:

```
platform/storefront-build/
├── .github/
│   └── workflows/
│       └── build-and-deploy.yml      # the reusable workflow
├── default-storefront/
│   ├── Dockerfile                    # used when customer has none
│   └── docker-entrypoint.sh          # placeholder substitution at boot
├── scripts/
│   └── smoke-deploy.sh               # operator-runnable end-to-end check
├── README.customer.md                # customer-facing docs (the snippet)
└── README.md                         # this file (operator-facing)
```

## Why it lives here, not as a standalone repo

For v1 we want to iterate on the workflow alongside the control-plane endpoint
without context-switching between two repos. Once the workflow is stable and
we've onboarded one real custom-storefront tenant end-to-end, we split it out:

```bash
# When ready (manual step):
git subtree split --prefix=platform/storefront-build/ -b storefront-build
# Then push that branch as the initial commit to a fresh nolbir-io/storefront-build repo.
# Tag v1.0.0 with a signed annotated tag; never move v1.
```

Until then, **this directory is the canonical source**. Don't fork.

## Versioning policy

The customer references `@v1`. We ship `@v1.0.0` (immutable, signed) and move
the floating `v1` tag to point at the latest patch:

- Backwards-compatible additions → new patch (`v1.0.1`), move `v1`
- Backwards-compatible new optional inputs → new minor (`v1.1.0`), move `v1`
- Breaking changes → new major (`v2.0.0`); do NOT move `v1`. Customers opt in
  by editing one line. Sunset old majors with 6-month notice (gotcha V3).

When we cut releases:

```
git tag -s v1.0.0 -m 'Initial release'
git tag -fs v1     -m 'Floating major'   # only on patch/minor moves
git push --tags
```

## What ships in v1

See ADR `0002-vercel-style-custom-storefront-deploys.md` Phase 3. In short:

1. The reusable workflow handles checkout, Dockerfile detection, build,
   GHCR push, OIDC-token mint, nonce gen, and the POST to the deploy
   endpoint. 15-min job timeout.
2. The default Dockerfile + entrypoint cover customers without their own.
3. Two repo secrets at the customer side:
   - `NOLBIR_DEVOPS_API_KEY` — per-tenant, embeds the slug
   - `NOLBIR_GHCR_TOKEN` — org-shared write token for `nolbir-io`'s GHCR namespace
4. The control-plane URL (used both for the deploy POST target and the OIDC
   audience) defaults to the `NOLBIR_CONTROL_PLANE_URL` workflow input,
   `https://control-plane.nolbir.io` if unset.

## Pre-flight before the public repo split

Before we publish:

- [ ] Branch protection on `main`: 2 reviewers + signed commits + passing CI
- [ ] Tag protection on `v*`: nobody can move tags after creation
- [ ] CODEOWNERS: ≥2 maintainers
- [ ] First real custom-storefront tenant onboarded end-to-end on the
      private path, gotchas surfaced and fixed
- [ ] Customer-facing README copy-edited

This list mirrors ADR § S-6 (org hardening).
