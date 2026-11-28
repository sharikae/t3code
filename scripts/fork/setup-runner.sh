#!/usr/bin/env bash
# mc の runner（Linux の使い捨てコンテナ。sudo なし・docker あり）で、t3code の開発の準備を 1 コマンドで整える。
#
#   scripts/fork/setup-runner.sh             vp（Node と pnpm の版も vp が揃える）・依存・Playwright の Chromium・Electron
#   scripts/fork/setup-runner.sh --toolbox   加えて道具箱のイメージ（デスクトップの Linux ビルド・Android。scripts/fork/toolbox.sh）
#
# 版の正はリポジトリ: vite-plus は pnpm-workspace.yaml の catalog、Node は package.json の engines.node、
# pnpm は packageManager。何度流してもよい（入っているものは飛ばす）。
# 終わったら、使うシェルで `. ~/.config/vite-plus/env` を読む（vp と、版を揃えた node・pnpm が PATH に入る）。
set -euo pipefail

repo="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
cd "$repo"

export VP_BIN_DIR="$HOME/.local/share/vite-plus/bin"
export VP_DATA_DIR="$HOME/.local/share/vite-plus"
export VP_CACHE_DIR="$HOME/.cache/vite-plus"

vp_version="$(sed -nE 's/^  vite-plus: ([0-9][^ ]*)$/\1/p' pnpm-workspace.yaml)"
[[ -n "$vp_version" ]] || { echo "pnpm-workspace.yaml の catalog に vite-plus の版が無い" >&2; exit 1; }

if ! "$VP_BIN_DIR/vp" --version 2> /dev/null | grep -qx "vp v$vp_version"; then
  echo "== vite-plus $vp_version を入れる"
  installer="$(mktemp)"
  curl -fsSL https://vite.plus -o "$installer"
  # 配布物は npm の provenance つきのものだけを入れる作り（インストーラが検査する）
  VP_VERSION="$vp_version" VP_NODE_MANAGER=yes bash "$installer"
  rm -f "$installer"
fi
# shellcheck disable=SC1091
. "$HOME/.config/vite-plus/env"

echo "== 依存（vp i）"
vp i

echo "== Playwright の Chromium（web の browser テストと画面の確認）"
node apps/web/node_modules/playwright/cli.js install --only-shell chromium

echo "== Electron の実行環境"
vp run --filter @t3tools/desktop ensure:electron

if [[ "${1:-}" == "--toolbox" ]]; then
  echo "== 道具箱のイメージ"
  scripts/fork/toolbox.sh image
fi

echo
echo "== 揃ったもの"
echo "node $(node -v) / pnpm $(pnpm -v) / $(vp --version | head -1)"
mem_max="$(cat /sys/fs/cgroup/memory.max 2> /dev/null || echo max)"
if [[ "$mem_max" != "max" ]] && ((mem_max < 7 * 1024 * 1024 * 1024)); then
  echo "注意: この箱のメモリの上限は $((mem_max / 1024 / 1024)) MiB。web のビルド（vp run build・build:desktop）は 4 GiB で落ちる。"
  echo "      mc のセッションは --class large で起こすか、重いビルドを scripts/fork/toolbox.sh run で流す。"
fi
if ! command -v c++ > /dev/null; then
  echo "注意: c++ が無い。mobile の t3-highlights のテストは C++ をビルドするので、scripts/fork/toolbox.sh run で流す。"
fi
if ! docker version > /dev/null 2>&1; then
  echo "注意: docker が使えない。デスクトップの Linux ビルドと Android は道具箱が要る。"
fi
echo "次: . ~/.config/vite-plus/env してから vp run dev（手順は .agents/skills/fork-runner-verify/SKILL.md）"
