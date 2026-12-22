# Signal Nexus deploy template

English is canonical. The Japanese mirror is [README_JA.md](README_JA.md).

Generate a private repository from this template. The repository deploys one Analytics VM. It does not contain the core source, a venue source tree, or a secret value.

The deployment authority is the [Community Deployment Guide](https://github.com/SignalNexus/signal-nexus/blob/main/docs/COMMUNITY_DEPLOYMENT_GUIDE.md) in `SignalNexus/signal-nexus`.

`core-pin` is `4f6529367888391e47ccc634b09738ef8baea716`. That commit of `SignalNexus/signal-nexus` runs `deploy.futures_read` only when `BUILTIN_VENUES` contains `mexc_futures`. `.github/workflows/deploy.yml` uses that same commit for the `uses` ref and for `core_sha`. The core tree is `SignalNexus/signal-nexus`.

## Before the first run

1. Copy the seven required files from `config/examples/` to `config/<name>` without the `.example` suffix: `locale.yml`, `month_target.yml`, `ops_schedule.yml`, `protective_exit.yml`, `strategies.yml`, `strategy_results.yml`, and `venues.yml`. Edit them. An empty file or invalid YAML is rejected. `render-build.sh` copies these live files, not the examples, and checks that each copied file matches the caller source by SHA-256. Those seven files are caller-owned runtime configuration. The public core does not ship `config/` or `ops/`. Do not place `ops/runtime` beside this repository or beside `.core`. `roi_basis.yml` is optional and is not one of the seven. Core starts without it. Copy `config/examples/roi_basis.yml.example` to `config/roi_basis.yml` only when ROI should follow venue capital. When `config/roi_basis.yml` is present and non-empty, `render-build.sh` copies it to `.core/config/roi_basis.yml`. An empty `config/roi_basis.yml` is rejected. It is a `venue_capital` map. Each venue holds inclusive `start`, `end`, and `capital_usd` ranges. Ranges on one venue must not overlap. A later overlapping row is ignored. PnL・Vol sums the ranges that cover the fill's UTC date. Strategy Balance uses the range that covers today for that venue. `risk_limits.yml` is not part of this template. WP9b risk-limit flags stay off unless a separate release enables them. Unexpected `config/*.yml` names are rejected.
2. Leave `venueadd/venues.yaml` as `venues: []` until a purchased venue is added. Each added `sha` is 40 hex characters. When the list is not empty, store one fine-grained personal access token as the `VENUEADD_READ_TOKEN` secret. Signal Nexus does not keep that token.
3. Create the Actions variables and secrets named in [deploy/target.env.example](deploy/target.env.example). The guide lists which nine secrets are required for the first run and which names wait. Set `DEPLOY_ANALYTICS` to `true` immediately before that run. Do not commit the values. Store them only as GitHub repository secrets and as Render environment values. `WEBHOOK_SECRET` and `ANALYTICS_API_SECRET` must be at least 24 characters. A configured secret shorter than 24 characters stops the process.

The Render build command is `bash render-build.sh && pip install -r .core/requirements.txt`. The start command is `cd .core && uvicorn app.main:app --host 0.0.0.0 --port $PORT`.

When you move to a newer public core commit, put that commit in `core-pin` and in both places in `deploy.yml`. The pin job stops when they differ.

## Run

Wait until the Render service `GET /health` returns `{"status":"ok"}`. Then run the `deploy` workflow with `workflow_dispatch`. The workflow passes each secret by name into the public reusable workflow. It does not contain a host name. `venues: []` does not need `VENUEADD_READ_TOKEN`. `BUILTIN_VENUES=none` does not require MEXC futures secrets.

## Repository access

The workflow accepts one `venueadd_read_token`. The caller stores that value as `VENUEADD_READ_TOKEN`. It is a fine-grained personal access token whose resource owner is the organization that owns the venue repositories, with Contents: Read, for repositories that caller can already read. `venues: []` needs no token.

The caller is an outside collaborator with Read on each purchased repository. A row for a repository the token cannot read fails the fetch, and the host job does not restart. A refund removes the manifest row, runs deploy once, and then removes that Read grant. Removing Read while the row remains fails the next deploy before restart. The installed tree is removed by the green deploy that no longer names it.

## Rollback

Rollback stays on this caller. Set `core-pin` and both commits in `deploy.yml` back to the last public core commit that deployed successfully. Run `deploy` again. Do not delete the previous `config/strategies.yml` until that run is green. A failed first deploy sets `DEPLOY_ANALYTICS` to false and, on a retry, uses a new SSH key and a new database password.

## Troubleshooting

Failures on the Community Deployment path are listed in the public [Troubleshooting](https://github.com/SignalNexus/signal-nexus/blob/main/docs/operations/TROUBLESHOOTING.md) chapter. That chapter does not add a required fact. The template-specific build stops are:

| Symptom | What to do |
| --- | --- |
| `venues.yml is missing` or another required name | Copy that example to `config/<name>` and rebuild |
| `roi_basis.yml is empty` | Delete the empty file, or write a non-empty `venue_capital` map |
| `is invalid YAML` | Fix the named file and rebuild |
| `unexpected config path` | Remove any `config/*.yml` that is not one of the seven required files or optional `roi_basis.yml` |
| `ops/runtime is not a caller config path` | Move caller files into `config/` and remove the sibling `ops/runtime` directory |
| `core-pin must be 40 hex characters` | Restore the 40-character pin |
| `public core fetch failed` | Check network access to `SignalNexus/signal-nexus` and keep the pin unchanged unless you intend an upgrade |
| Process stops on a short secret | Use at least 24 characters for `WEBHOOK_SECRET` and `ANALYTICS_API_SECRET` |
| Render `GET /health` is not `{"status":"ok"}` | Do not start `workflow_dispatch`. Read the Render build log. Confirm the seven live files exist in `config/` |

## Uninstall

This template does not delete another caller's repository. To stop this hosted environment, set `DEPLOY_ANALYTICS` to false, stop the Render Web Service, and remove this caller's Linux host only after the owner of that environment approves the removal. Secret values stay in GitHub and Render until those accounts delete them.

## Costs

A hosted Community deploy uses GitHub Actions, a Render Web Service, and one Linux VM on the caller's accounts. Those products can create charges. A purchased venue is optional and is not required for health or `dry_run`. Control, Fundamental, and Research are optional, are not part of this template, and are not required to start Core.
