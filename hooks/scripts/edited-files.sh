#!/usr/bin/env bash
# 呼び出し元の input・event_cwd から、編集したファイルの files 配列と、同じ添字にそのファイルが属するリポジトリのルートを持つ project_dirs 配列を作る。
# 失敗が明示された編集は除外する。改名は移動先を使い、削除されたファイルは整形しない。
paths=$(jq -c '[
  if (.tool_response | type) == "object" and .tool_response.success == false then empty
  elif .tool_name == "apply_patch" then
    (.tool_input.command | split("\n")) as $lines
    | range(0; $lines | length) as $i
    | select(($lines[$i + 1] // "" | startswith("*** Move to: ")) | not)
    | $lines[$i]
    | capture("^\\*\\*\\* (?:Add File|Update File|Move to): (?<path>.+)$").path
  elif (.tool_name == "Write" or .tool_name == "Edit" or .tool_name == "MultiEdit") then
    .tool_input.file_path // .tool_response.filePath // empty
  else empty end
] | unique' <<< "$input") || exit 2

files=()
project_dirs=()
while IFS= read -r -d '' path; do
  case "$path" in /*) ;; *) path="$event_cwd/$path" ;; esac
  [ -f "$path" ] || continue
  # ../ とリンクを解決し、ファイルの実体がある場所からリポジトリを求める。
  # 末尾が改行のファイル名も、コマンド置換で欠けないようにする。
  path=$(realpath "$path" && printf '.') || exit 2
  path=${path%$'\n.'}
  # 実パスとリンク経由のパスが同じファイルを指しても、整形は1回にする。
  for file in "${files[@]}"; do
    [ "$file" != "$path" ] || continue 2
  done
  # どのリポジトリの作業ツリーにも属さないファイルは対象にしない。
  # 末尾の / は、/ 直下のファイルで -C が空になり、起動した場所のリポジトリを指すのを防ぐ。
  project_dir=$(git -C "${path%/*}/" rev-parse --show-toplevel 2>/dev/null) || continue
  # .git の中のファイルでは、ファイルを含まない作業ツリーが返ることがある。後の処理はファイルがルートの下にある前提で動く。
  case "$path" in "$project_dir"/*) ;; *) continue ;; esac
  files+=("$path")
  project_dirs+=("$project_dir")
done < <(jq -j '.[] | ., "\u0000"' <<< "$paths")
