# Agent Plugins

Claude Code と OpenAI Codex で同じ `SKILL.md` とフックのスクリプトを使う、開発用スキル（Skills）とフック（Hooks）のリポジトリです。

## 導入方法

各ツールのCLIからユーザー単位でプラグインを登録・インストールします。手動でこのリポジトリをcloneする必要はありません。

| ツール | インストール手順 |
|---|---|
| Claude Code | `claude plugin marketplace add shin4488/agent-plugins --scope user`<br>`claude plugin install agent-plugins@agent-plugins --scope user` |
| Codex | `codex plugin marketplace add shin4488/agent-plugins`<br>`codex plugin add agent-plugins@agent-plugins` |

- インストール後はツールを再起動（リロード）して反映します。
- 動作環境として、ホストマシンに Bash、Git、jq、realpath が必要です。

## 提供スキル一覧

| スキル | 主な役割 |
|---|---|
| `coordinate-sessions` | 守る条件を保ったまま、作業を親セッションの計画と記録のもとで子セッションに分けて進行 |
| `create-branch` | 基点ブランチを確認し、作業ブランチを作成 |
| `commit` | 変更内容を意味のある単位にまとめてコミット |
| `create-pr` | 変更内容と検証結果をまとめたプルリクエストを作成 |
| `verify-changes` | 変更の動作検証、機密情報の有無、ドキュメントの整合性を確認 |
| `post-merge` | マージ後の反映とCIの確認（失敗時の対応を含む）・本番デプロイ・本番確認・リリースと、不要になったものの削除 |
| `release` | リポジトリの規約に沿ったタグ打ち・リリースノート作成 |
| `pin-github-actions` | 外部GitHub Actionsの参照をcommit SHAに固定・検証 |
| `review-dependabot-prs` | 依存関係更新PRの変更内容・CI状態をチェックし、マージ可否を判断 |
| `fix-security-alerts` | GitHubの検出結果・解析警告を切り分け、修正PRを作成して解消を確認 |
| `spec-based-testing` | 仕様と振る舞いに基づくテストケースの設計 |
| `security-review` | 入力値・権限・通信などのセキュリティ観点でのレビュー・改善 |
| `clear-writing` | 文書・PR本文・コードコメントなどを、読み手に自然で正確に伝わるように書くための考え方 |

## 編集後フック（post-edit）

ツールによるファイル編集（Write・Edit・MultiEdit・apply_patch）の後に、編集したファイルのコード整形や静的解析（lint）を実行します。処理は、編集したファイルが属するGitリポジトリを対象に実行します。セッションの作業ディレクトリは、Gitリポジトリでなくても、別のリポジトリでもかまいません。失敗した編集、削除したファイル、どのGitリポジトリにも属さないファイルは対象にしません。

```mermaid
flowchart LR
    Edit["エージェントによるファイル編集<br>（Write / Edit など）"] --> Hook["共通フック実行<br>（編集したファイルと、<br>それが属するリポジトリの特定）"]
    Hook --> Check{"リポジトリ固有の<br>.claude/hooks/post-edit.sh<br>が存在するか？"}
    Check -->|Yes| Custom["リポジトリ専用の検査・整形を実行<br>（Docker、Makefileなど）"]
    Check -->|No| Default["共通の標準処理を実行<br>（Terraform・Biome）"]
    Custom --> Finish["完了（指摘があればエージェントにフィードバック）"]
    Default --> Finish
```

### 対象のリポジトリの決め方

編集したファイルごとに、そのファイルがあるディレクトリで `git rev-parse --show-toplevel` を実行して求めます。

| 場面 | 扱い |
|---|---|
| 相対パスで渡されたファイル | 編集時の作業ディレクトリを基準に解決します |
| シンボリックリンク | リンク先のファイルがあるリポジトリを対象にします |
| サブモジュール・worktree・リポジトリの中に置いた別のリポジトリの中のファイル | ファイルを含む最も内側のリポジトリ（サブモジュールやworktreeのルート）を対象にします。外側のリポジトリは対象にしません |
| 1回の編集が複数のリポジトリにまたがる場合 | リポジトリごとに1回ずつ実行します |
| `.git` ディレクトリの中のファイル | 対象にしません |

作業ディレクトリとして開いていないリポジトリでも、エージェントがその中のファイルを編集すると、そのリポジトリの `.claude/hooks/post-edit.sh` や `node_modules` のBiomeを実行します。内容を確かめていないリポジトリのファイルを、エージェントに編集させないでください。

### 標準処理の対象

| 対象 | 処理 |
|---|---|
| Terraform（`.tf`） | 編集したファイルだけを `terraform fmt` で整形します。そのディレクトリが初期化済み（`.terraform` がある）なら、`terraform validate` も実行します |
| Web関連ファイル（`.ts`、`.tsx`、`.js`、`.jsx`、`.json`、`.jsonc`、`.css`、`.html`） | ファイルと同じか上位のディレクトリ（リポジトリのルートまで）に `biome.json` か `biome.jsonc` があり、その場所か上位の `node_modules` にBiomeがインストールされている場合に、`biome check --write` を実行します |

ツールが見つからない場合や、Terraformが未初期化の場合は、スキップした理由を出力します。ツールのインストールや `terraform init` は行いません。

### リポジトリ固有のカスタマイズ

対象のリポジトリのルートに `.claude/hooks/post-edit.sh` を置くと、標準処理の代わりにこのスクリプトを実行します。Docker内でのテストや専用のLinterなど、リポジトリ固有の検査・整形に使います。

| 項目 | 内容 |
|---|---|
| 実行方法 | shebangに関係なく `bash` で実行します。実行権限は要りません |
| 作業ディレクトリ | 対象のリポジトリのルート |
| 引数 | 編集したファイルの絶対パス（シンボリックリンクを解決したもの）。1回の編集でそのリポジトリの複数のファイルを変えた場合は、まとめて1回で渡します |
| 標準入力 | 編集イベントのJSONは渡しません |
| 結果 | 標準出力・標準エラー出力・終了コードをそのまま返します。両ツールが標準エラー出力をエージェントに渡すのは終了コードが2のときだけなので、指摘を渡すときは標準エラー出力に書いて2で終えます。1回の編集が複数のリポジトリにまたがった場合は、すべてのリポジトリの出力を返し、終了コードは、2で終えたリポジトリがあれば2、なければ最後に0以外で終えたリポジトリのものにします |
| 時間の上限 | `hooks/hooks.json` の `timeout`（秒）を超えると、フック全体が中止され、出力は返りません |

`.claude/hooks/post-edit.sh` がシンボリックリンクでリポジトリ外のファイルを指す場合は、このスクリプトも標準処理も実行しません。

## ディレクトリ構成

```text
agent-plugins/
├── .claude-plugin/       # Claude Code 向けプラグイン定義と、両ツールが読むマーケットプレイス定義
├── .codex-plugin/        # Codex 向けプラグイン定義
├── skills/               # 各スキルの定義（SKILL.md）
├── hooks/                # フック設定と共通実行スクリプト
│   ├── hooks.json
│   └── scripts/
└── tests/                # 編集後フックのテスト
```

## プラグインの更新

```bash
# Claude Code
claude plugin marketplace update agent-plugins
claude plugin update agent-plugins@agent-plugins --scope user

# Codex
codex plugin marketplace upgrade agent-plugins
codex plugin add agent-plugins@agent-plugins
```

## リポジトリのCode scanning

[Shell code scanning](.github/workflows/code-scanning.yml) がmainへのpush、PR、毎週の実行でShellCheckの結果をGitHubのSecurity → Code scanningへ登録します。シェルを実行せずに解析し、エントリーポイントの `post-edit.sh`・`format-lint.sh` と、`post-edit.sh` がsourceする `edited-files.sh` を対象にします。エントリーポイントを追加した場合はworkflowの対象も更新してください。

公開リポジトリの標準Ubuntu runnerだけを使い、Actionsのartifact保存・キャッシュ・大型runnerは使いません。非公開化された場合はジョブを実行しません。ShellCheckはシェルの静的解析であり、Markdownの指示内容やすべての脆弱性を検証するものではありません。
