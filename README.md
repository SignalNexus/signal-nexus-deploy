# Signal Nexus deploy template

English is canonical. The Japanese mirror is [README_JA.md](README_JA.md).

Generate a private repository from this template. The repository deploys one Analytics VM. It does not contain the core source, a venue source tree, or a secret value.

The deployment authority is the [Community Deployment Guide](https://github.com/SignalNexus/signal-nexus/blob/main/docs/COMMUNITY_DEPLOYMENT_GUIDE.md) in `SignalNexus/signal-nexus`.

`core-pin` is `4f6529367888391e47ccc634b09738ef8baea716`. That commit of `SignalNexus/signal-nexus` runs `deploy.futures_read` only when `BUILTIN_VENUES` contains `mexc_futures`. `.github/workflows/deploy.yml` uses that same commit for the `uses` ref and for `core_sha`. The core tree is `SignalNexus/signal-nexus`.

## Before the first run

1. Copy the seven required files from `config/examples/` to `config/<name>` without the `.example` suffix: `locale.yml`, `month_target.yml`, `ops_schedule.yml`, `protective_exit.yml`, `strategies.yml`, `strategy_results.yml`, and `venues.yml`. Edit them. An empty file or invalid YAML is rejected. `render-build.sh` copies these live files, not the examples, and checks that each copied file matches the caller source by SHA-256. Those seven files are caller-owned runtime configuration. The public core does not ship `config/` or `ops/`. Do not place `ops/runtime` beside this repository or beside `.core`. `roi_basis.yml` is optional and is not one of the seven. Core starts without it. Copy `config/examples/roi_basis.yml.example` to `config/roi_basis.yml` only when ROI should follow venue capital. When `config/roi_basis.yml` is present and non-empty, `render-build.sh` copies it to `.core/config/roi_basis.yml`. An empty `config/roi_basis.yml` is rejected. It is a `venue_capital` map. Each venue holds inclusive `start`, `end`, and `capital_usd` ranges. Ranges on one venue must not overlap. A later overlapping row is ignored. PnL・Vol sums the ranges that cover the fill's UTC date. Strategy Balance uses the range that covers today for that venue. `risk_limits.yml` is not part of this template. WP9b risk-limit flags stay off unless a separate release enables them. Unexpected `config/*.yml` names are rejected.
2. Leave `venueadd/venues.yaml` as `venues: []` until a purchased venue is added. Each added `sha` is 40 hex characters. When the list is not empty, store one fine-grained personal access token as the `VENUEADD_READ_TOKEN` secret. Signal Nexus does not keep that token.
3. Create the Actions variables and secrets named in [deploy/target.env.example](deploy/target.env.example). The guide lists which nine secrets are required for the first run and which names wait. Set `DEPLOY_ANALYTICS` to `true` immediately before that run. Do not commit the values.

The Render build command is `bash render-build.sh && pip install -r .core/requirements.txt`. The start command is `cd .core && uvicorn app.main:app --host 0.0.0.0 --port $PORT`.

When you move to a newer public core commit, put that commit in `core-pin` and in both places in `deploy.yml`. The pin job stops when they differ.

## Local dry-run

A first safe check does not need Render, a Linux VM, GitHub deploy secrets, or venue API keys. Use this path before any hosted deploy.

Prerequisites: Git, Python 3.12, `pip`, and `curl`.

1. Copy the seven required files as in step 1 above. Leave `roi_basis.yml` absent unless ROI should follow venue capital.
2. Fetch the pinned public core and copy caller config:

```bash
bash render-build.sh
python3 -m pip install -r .core/requirements.txt
```

3. Export local dummy secrets of at least 24 characters. Keep `EXECUTION_MODE=dry_run`. Do not set `EXECUTION_MODE=live`.

```bash
export EXECUTION_MODE=dry_run
export KILL_SWITCH=false
export WEBHOOK_SECRET=replace-with-local-secret-01
export ANALYTICS_API_SECRET=replace-with-local-analytics-secret
```

4. Start Core from `.core` and confirm health:

```bash
cd .core
uvicorn app.main:app --host 127.0.0.1 --port 8000
```

In another shell, `curl -fsS http://127.0.0.1:8000/health` must return `{"status":"ok"}`.

5. Send one dry-run webhook. Replace `BAR_TIME` with the current UTC time in `YYYY-MM-DDTHH:MM:SSZ`.

```bash
curl -sS -X POST http://127.0.0.1:8000/webhook \
  -H "Content-Type: application/json" \
  -d "{\"secret\":\"replace-with-local-secret-01\",\"strategy_id\":\"example-btc-spot\",\"symbol\":\"BTC/USDT\",\"action\":\"BUY\",\"bar_time\":\"BAR_TIME\",\"client_order_id\":\"local-dry-1\"}"
```

The response status is `dry_run`. Stop the process with Ctrl+C.

This local path does not place an order. Hosted deploy, `DEPLOY_ANALYTICS=true`, and `EXECUTION_MODE=live` stay off until the owner explicitly approves them.

## Troubleshooting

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
| `GET /health` fails | Read the uvicorn log. Confirm `.core/config` contains the seven required files |
| Webhook returns 401 | Send the same `WEBHOOK_SECRET` that the process was started with |
| Webhook returns 422 `venue is disabled` | Enable that venue in caller `venues.yml`, rebuild, and restart |

## Uninstall

For a local dry-run, stop uvicorn, then delete `.core` and any local secret exports. Caller `config/*.yml` can stay for the next dry-run or be deleted with the clone.

For a hosted environment, set `DEPLOY_ANALYTICS` to false, stop the Render service, and remove the caller host only after the owner approves that removal. This template does not delete another caller's repository.

## Costs

Local dry-run uses only the public core fetch and this repository. It does not require a paid Render plan, a VM, or a venue purchase.

A hosted Community deploy uses GitHub Actions, a Render Web Service, and one Linux VM. Those products can create charges on the caller's accounts. A purchased venue is optional and is not required for health or dry-run. Control, Fundamental, and Research are optional and are not required to start Core.

## Run

Wait until the Render service `GET /health` returns `{"status":"ok"}`. Then run the `deploy` workflow with `workflow_dispatch`. The workflow passes each secret by name into the public reusable workflow. It does not contain a host name. `venues: []` does not need `VENUEADD_READ_TOKEN`. `BUILTIN_VENUES=none` does not require MEXC futures secrets.

## Repository access

The workflow accepts one `venueadd_read_token`. The caller stores that value as `VENUEADD_READ_TOKEN`. It is a fine-grained personal access token whose resource owner is the organization that owns the venue repositories, with Contents: Read, for repositories that caller can already read. `venues: []` needs no token.

The caller is an outside collaborator with Read on each purchased repository. A row for a repository the token cannot read fails the fetch, and the host job does not restart. A refund removes the manifest row, runs deploy once, and then removes that Read grant. Removing Read while the row remains fails the next deploy before restart. The installed tree is removed by the green deploy that no longer names it.

## Rollback

Rollback stays on this caller. Set `core-pin` and both commits in `deploy.yml` back to the last public core commit that deployed successfully. Run `deploy` again. Do not delete the previous `config/strategies.yml` until that run is green. A failed first deploy sets `DEPLOY_ANALYTICS` to false and, on a retry, uses a new SSH key and a new database password.
