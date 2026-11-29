#!/usr/bin/env bash
set -e

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
input=$(cat)
# 編集したファイルの相対パスの基準にする。
event_cwd=$(jq -er '.cwd | strings | select(length > 0)' <<< "$input")

# 両ツールの入力差をここで吸収し、リポジトリ側にJSON解析を複製させない。
source "$script_dir/edited-files.sh"

status=0
for i in "${!files[@]}"; do
  # 対象のリポジトリは、セッションの作業ディレクトリではなく、編集したファイルの場所で決まる。
  # 同じリポジトリのファイルは、最初の1件の番にまとめて渡す。
  project_dir=${project_dirs[$i]}
  targets=()
  for j in "${!files[@]}"; do
    [ "${project_dirs[$j]}" = "$project_dir" ] || continue
    [ "$j" -ge "$i" ] || continue 2
    targets+=("${files[$j]}")
  done
  code=0
  (
    cd "$project_dir" || exit
    # リポジトリ専用の処理があれば優先する。共通処理と二重には実行しない。
    hook="$project_dir/.claude/hooks/post-edit.sh"
    if [ -f "$hook" ]; then
      hook=$(realpath "$hook")
      # リポジトリ外のシェルをリンク経由で実行しない。リポジトリ自体の信頼確認は利用者が行う。
      case "$hook" in "$project_dir"/*) ;; *) exit 0 ;; esac
      # 出力と終了コードをそのまま返し、リポジトリ側の失敗を共通側で成功にしない。
      exec bash "$hook" "${targets[@]}"
    fi
    exec bash "$script_dir/format-lint.sh" "${targets[@]}"
  ) || code=$?
  # 両ツールは終了コードが2のときだけ標準エラー出力をエージェントに渡すため、2をほかのリポジトリの終了コードで上書きしない。
  [ "$status" -eq 2 ] || [ "$code" -eq 0 ] || status=$code
done
exit "$status"
