# Signal Nexus deploy テンプレート

このファイルは日本語の写しです。正本は [README.md](README.md) です。

このテンプレートからプライベートなリポジトリを作ります。そのリポジトリが、一つの Analytics VM を配備します。コアのソース、会場のソース、秘密の値は入りません。

配備の正本は、`SignalNexus/signal-nexus` の [Community Deployment Guide](https://github.com/SignalNexus/signal-nexus/blob/main/docs/COMMUNITY_DEPLOYMENT_GUIDE.md) です。

`core-pin` は `4f6529367888391e47ccc634b09738ef8baea716` です。`SignalNexus/signal-nexus` のその commit は、`BUILTIN_VENUES` に `mexc_futures` が含まれるときだけ `deploy.futures_read` を実行します。`.github/workflows/deploy.yml` は、`uses` の ref と `core_sha` に同じ commit を使います。コアのツリーは `SignalNexus/signal-nexus` です。

## 最初の実行の前

1. 必須の七つを `config/examples/` から、`.example` を外した `config/<name>` へコピーします。対象は `locale.yml`、`month_target.yml`、`ops_schedule.yml`、`protective_exit.yml`、`strategies.yml`、`strategy_results.yml`、`venues.yml` です。編集します。空のファイルと不正な YAML は拒否されます。`render-build.sh` がコピーするのは、これらの実ファイルであり、例ではありません。コピー後は、呼び出し元の原本と SHA-256 が一致することを確認します。この七つのファイルは呼び出し元が所有する runtime 設定です。公開コアは `config/` も `ops/` も送りません。このリポジトリの隣、または `.core` の隣に `ops/runtime` を置かないでください。`roi_basis.yml` は任意で、この7ファイルには含まれません。無くても Core は起動します。ROI を会場の資金で出すときだけ、`config/examples/roi_basis.yml.example` を `config/roi_basis.yml` へコピーします。`config/roi_basis.yml` があり、空でないときだけ、`render-build.sh` が `.core/config/roi_basis.yml` へコピーします。空の `config/roi_basis.yml` は拒否されます。中身は `venue_capital` です。会場ごとに、含む `start`、`end`、`capital_usd` の期間を並べます。一つの会場の期間は重ねません。重なる後の行は無視します。PnL・Vol は、約定の UTC 日付を含む期間を会場ごとに足します。Strategy Balance は、今日を含むその会場の期間を使います。`risk_limits.yml` はこのテンプレートに含めません。WP9b の risk-limit flag は、別の release が有効にするまで off です。想定外の `config/*.yml` は拒否されます。
2. 購入した会場を足すまで、`venueadd/venues.yaml` は `venues: []` のままです。足す `sha` は 16 進 40 文字です。一覧が空でないときは、fine-grained personal access token を一つ、`VENUEADD_READ_TOKEN` の secret として置きます。Signal Nexus はその token を保持しません。
3. [deploy/target.env.example](deploy/target.env.example) の変数と secret を Actions に作ります。ガイドが、初回に必要な九つと、待つ名前を分けています。`DEPLOY_ANALYTICS` は、その実行の直前に `true` にします。値は commit しません。

Render の build command は `bash render-build.sh && pip install -r .core/requirements.txt` です。start command は `cd .core && uvicorn app.main:app --host 0.0.0.0 --port $PORT` です。

新しい公開コアの commit に移すときは、その commit を `core-pin` と `deploy.yml` の二か所に書きます。一致しないときは、pin の確認で止まります。

## Local dry-run

最初の安全確認に、Render、Linux VM、GitHub の deploy secret、会場の API key は不要です。ホスト配備の前に、この経路を使います。

前提は Git、Python 3.12、`pip`、`curl` です。

1. 上の手順1どおり、必須の七つをコピーします。ROI を会場資金で出さない限り、`roi_basis.yml` は置きません。
2. pin した公開コアを取得し、呼び出し元の設定をコピーします。

```bash
bash render-build.sh
python3 -m pip install -r .core/requirements.txt
```

3. 24文字以上の local 用 dummy secret を export します。`EXECUTION_MODE=dry_run` のままにします。`EXECUTION_MODE=live` は設定しません。

```bash
export EXECUTION_MODE=dry_run
export KILL_SWITCH=false
export WEBHOOK_SECRET=replace-with-local-secret-01
export ANALYTICS_API_SECRET=replace-with-local-analytics-secret
```

4. `.core` から Core を起動し、health を確認します。

```bash
cd .core
uvicorn app.main:app --host 127.0.0.1 --port 8000
```

別の shell で `curl -fsS http://127.0.0.1:8000/health` が `{"status":"ok"}` を返すことを確認します。

5. dry-run の webhook を1回送ります。`BAR_TIME` は現在の UTC を `YYYY-MM-DDTHH:MM:SSZ` で入れます。

```bash
curl -sS -X POST http://127.0.0.1:8000/webhook \
  -H "Content-Type: application/json" \
  -d "{\"secret\":\"replace-with-local-secret-01\",\"strategy_id\":\"example-btc-spot\",\"symbol\":\"BTC/USDT\",\"action\":\"BUY\",\"bar_time\":\"BAR_TIME\",\"client_order_id\":\"local-dry-1\"}"
```

応答の status は `dry_run` です。Ctrl+C で止めます。

この local 経路は注文を出しません。ホスト配備、`DEPLOY_ANALYTICS=true`、`EXECUTION_MODE=live` は、所有者が明示承認するまで off です。

## Troubleshooting

| 症状 | 対応 |
| --- | --- |
| `venues.yml is missing` など必須名の欠落 | その example を `config/<name>` へコピーして再ビルドします |
| `roi_basis.yml is empty` | 空ファイルを消すか、空でない `venue_capital` を書きます |
| `is invalid YAML` | 名指しされたファイルを直して再ビルドします |
| `unexpected config path` | 必須7ファイルと任意の `roi_basis.yml` 以外の `config/*.yml` を外します |
| `ops/runtime is not a caller config path` | 呼び出し元ファイルを `config/` に置き、隣の `ops/runtime` を外します |
| `core-pin must be 40 hex characters` | 40文字の pin に戻します |
| `public core fetch failed` | `SignalNexus/signal-nexus` への到達を確認し、upgrade する意図がなければ pin は変えません |
| 短い secret で process が止まる | `WEBHOOK_SECRET` と `ANALYTICS_API_SECRET` を 24 文字以上にします |
| `GET /health` が失敗する | uvicorn の log を読み、`.core/config` に必須7ファイルがあることを確認します |
| webhook が 401 | process 起動時と同じ `WEBHOOK_SECRET` を送ります |
| webhook が 422 `venue is disabled` | 呼び出し元の `venues.yml` でその会場を有効にし、再ビルドして再起動します |

## Uninstall

local dry-run では uvicorn を止め、`.core` と local の secret export を消します。呼び出し元の `config/*.yml` は次の dry-run 用に残しても、clone ごと消しても構いません。

ホスト環境では `DEPLOY_ANALYTICS` を false にし、Render service を止め、呼び出し元 host の削除は所有者が承認したあとだけ行います。このテンプレートは、別の caller の repository を消しません。

## Costs

local dry-run が使うのは、公開コアの取得とこの repository だけです。有料の Render plan、VM、会場購入は不要です。

ホストした Community deploy は GitHub Actions、Render Web Service、Linux VM を使います。これらは caller のアカウントで課金されることがあります。購入会場は任意で、health と dry-run には不要です。Control、Fundamental、Research も任意で、Core の起動には不要です。

## 実行

Render の `GET /health` が `{"status":"ok"}` になるまで待ちます。そのあと `deploy` workflow を `workflow_dispatch` で実行します。各 secret は名前で、公開の reusable workflow へ渡します。workflow にホスト名はありません。`venues: []` に `VENUEADD_READ_TOKEN` は要りません。`BUILTIN_VENUES=none` は MEXC futures の secret を要求しません。

## リポジトリのアクセス

workflow が受けるのは、一つの `venueadd_read_token` です。caller はその値を `VENUEADD_READ_TOKEN` として置きます。これは fine-grained personal access token です。resource owner は会場リポジトリを持つ組織、権限は Contents: Read、範囲はその caller がすでに読めるリポジトリです。`venues: []` に token は要りません。

caller は、購入した各リポジトリの Read を持つ outside collaborator です。token が読めないリポジトリの行は取得に失敗し、ホスト job は再起動しません。返金は、manifest の行を外し、deploy を一度実行し、そのあと Read を外します。行が残ったまま Read を外すと、次の deploy は再起動の前に失敗します。導入済みのツリーは、その行を外した成功した deploy が削除します。

## Rollback

rollback はこの caller に留まります。`core-pin` と `deploy.yml` の二つの commit を、最後に配備が成功した公開コアの commit へ戻します。`deploy` を再実行します。その実行が成功するまで、以前の `config/strategies.yml` は消しません。失敗した初回 deploy は `DEPLOY_ANALYTICS` を false にし、再試行では新しい SSH 鍵と新しい database パスワードを使います。
