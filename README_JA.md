# Signal Nexus deploy テンプレート

このファイルは日本語の写しです。正本は [README.md](README.md) です。

このテンプレートからプライベートなリポジトリを作ります。そのリポジトリが、一つの Analytics VM を配備します。コアのソース、会場のソース、秘密の値は入りません。

配備の正本は、`SignalNexus/signal-nexus` の [Community Deployment Guide](https://github.com/SignalNexus/signal-nexus/blob/main/docs/COMMUNITY_DEPLOYMENT_GUIDE.md) です。

`core-pin` は `4f6529367888391e47ccc634b09738ef8baea716` です。`SignalNexus/signal-nexus` のその commit は、`BUILTIN_VENUES` に `mexc_futures` が含まれるときだけ `deploy.futures_read` を実行します。`.github/workflows/deploy.yml` は、`uses` の ref と `core_sha` に同じ commit を使います。コアのツリーは `SignalNexus/signal-nexus` です。

## 最初の実行の前

1. 必須の七つを `config/examples/` から、`.example` を外した `config/<name>` へコピーします。対象は `locale.yml`、`month_target.yml`、`ops_schedule.yml`、`protective_exit.yml`、`strategies.yml`、`strategy_results.yml`、`venues.yml` です。編集します。空のファイルと不正な YAML は拒否されます。`render-build.sh` がコピーするのは、これらの実ファイルであり、例ではありません。コピー後は、呼び出し元の原本と SHA-256 が一致することを確認します。この七つのファイルは呼び出し元が所有する runtime 設定です。公開コアは `config/` も `ops/` も送りません。このリポジトリの隣、または `.core` の隣に `ops/runtime` を置かないでください。`roi_basis.yml` は任意で、この7ファイルには含まれません。無くても Core は起動します。ROI を会場の資金で出すときだけ、`config/examples/roi_basis.yml.example` を `config/roi_basis.yml` へコピーします。`config/roi_basis.yml` があり、空でないときだけ、`render-build.sh` が `.core/config/roi_basis.yml` へコピーします。空の `config/roi_basis.yml` は拒否されます。中身は `venue_capital` です。会場ごとに、含む `start`、`end`、`capital_usd` の期間を並べます。一つの会場の期間は重ねません。重なる後の行は無視します。PnL・Vol は、約定の UTC 日付を含む期間を会場ごとに足します。Strategy Balance は、今日を含むその会場の期間を使います。`risk_limits.yml` はこのテンプレートに含めません。WP9b の risk-limit flag は、別の release が有効にするまで off です。想定外の `config/*.yml` は拒否されます。
2. 購入した会場を足すまで、`venueadd/venues.yaml` は `venues: []` のままです。足す `sha` は 16 進 40 文字です。一覧が空でないときは、fine-grained personal access token を一つ、`VENUEADD_READ_TOKEN` の secret として置きます。Signal Nexus はその token を保持しません。
3. [deploy/target.env.example](deploy/target.env.example) の変数と secret を Actions に作ります。ガイドが、初回に必要な九つと、待つ名前を分けています。`DEPLOY_ANALYTICS` は、その実行の直前に `true` にします。値は commit しません。GitHub の repository secret と Render の環境変数にだけ置きます。`WEBHOOK_SECRET` と `ANALYTICS_API_SECRET` は 24 文字以上です。設定した secret が 24 文字未満だと、プロセスは止まります。

Render の build command は `bash render-build.sh && pip install -r .core/requirements.txt` です。start command は `cd .core && uvicorn app.main:app --host 0.0.0.0 --port $PORT` です。

新しい公開コアの commit に移すときは、その commit を `core-pin` と `deploy.yml` の二か所に書きます。一致しないときは、pin の確認で止まります。

## 実行

Render の `GET /health` が `{"status":"ok"}` になるまで待ちます。そのあと `deploy` workflow を `workflow_dispatch` で実行します。各 secret は名前で、公開の reusable workflow へ渡します。workflow にホスト名はありません。`venues: []` に `VENUEADD_READ_TOKEN` は要りません。`BUILTIN_VENUES=none` は MEXC futures の secret を要求しません。

## リポジトリのアクセス

workflow が受けるのは、一つの `venueadd_read_token` です。caller はその値を `VENUEADD_READ_TOKEN` として置きます。これは fine-grained personal access token です。resource owner は会場リポジトリを持つ組織、権限は Contents: Read、範囲はその caller がすでに読めるリポジトリです。`venues: []` に token は要りません。

caller は、購入した各リポジトリの Read を持つ outside collaborator です。token が読めないリポジトリの行は取得に失敗し、ホスト job は再起動しません。返金は、manifest の行を外し、deploy を一度実行し、そのあと Read を外します。行が残ったまま Read を外すと、次の deploy は再起動の前に失敗します。導入済みのツリーは、その行を外した成功した deploy が削除します。

## Rollback

rollback はこの caller に留まります。`core-pin` と `deploy.yml` の二つの commit を、最後に配備が成功した公開コアの commit へ戻します。`deploy` を再実行します。その実行が成功するまで、以前の `config/strategies.yml` は消しません。失敗した初回 deploy は `DEPLOY_ANALYTICS` を false にし、再試行では新しい SSH 鍵と新しい database パスワードを使います。

## Troubleshooting

Community Deployment の経路で起きうる失敗は、公開の [Troubleshooting](https://github.com/SignalNexus/signal-nexus/blob/main/docs/operations/TROUBLESHOOTING.md) にあります。その章は、必須の事実を足しません。このテンプレート固有の build の停止は次です。

| 症状 | すること |
| --- | --- |
| `venues.yml is missing` または別の必須名 | その example を `config/<name>` へコピーし、build し直す |
| `roi_basis.yml is empty` | 空のファイルを消すか、空でない `venue_capital` を書く |
| `is invalid YAML` | 示されたファイルを直し、build し直す |
| `unexpected config path` | 必須の七つと任意の `roi_basis.yml` 以外の `config/*.yml` を外す |
| `ops/runtime is not a caller config path` | caller のファイルを `config/` へ移し、隣の `ops/runtime` を外す |
| `core-pin must be 40 hex characters` | 40 文字の pin に戻す |
| `public core fetch failed` | `SignalNexus/signal-nexus` への到達を確認し、upgrade する意図が無い限り pin は変えない |
| 短い secret でプロセスが止まる | `WEBHOOK_SECRET` と `ANALYTICS_API_SECRET` を 24 文字以上にする |
| Render の `GET /health` が `{"status":"ok"}` でない | `workflow_dispatch` を始めない。Render の build log を読む。七つの live ファイルが `config/` にあることを確認する |

## Uninstall

このテンプレートは、別の caller のリポジトリを消しません。このホスト環境を止めるときは、`DEPLOY_ANALYTICS` を false にし、Render の Web Service を止め、この caller の Linux ホストは、その環境の所有者が削除を認めたあとだけ外します。secret の値は、GitHub と Render のアカウントが消すまで残ります。

## Costs

ホストする Community deploy は、caller のアカウント上の GitHub Actions、Render の Web Service、Linux VM 一台を使います。これらの製品は課金を生むことがあります。購入した会場は任意で、health や `dry_run` には要りません。Control、Fundamental、Research は任意で、このテンプレートには含まれず、Core の起動にも要りません。
