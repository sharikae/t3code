#!/usr/bin/env bash
# 箱に無い道具（apt の libsecret・pkg-config・Xvfb・ImageMagick、Rust、JDK、Android SDK）が要る作業を、
# docker の兄弟コンテナ（scripts/fork/toolbox/Dockerfile）で流す。
#
#   scripts/fork/toolbox.sh image             道具箱のイメージを作る（初回 3〜5 分）
#   scripts/fork/toolbox.sh run <コマンド…>   作業ツリーを同じ絶対パスで bind し、今の場所（作業ツリーの外ならその根）で流す
#
# 例:
#   scripts/fork/toolbox.sh run vp run build:desktop
#   scripts/fork/toolbox.sh run vp run dist:desktop:linux
#   scripts/fork/toolbox.sh run bash -c 'xvfb-run -a node scripts/smoke-desktop-app.ts \
#     --executable "$(node -p "require(\"./apps/desktop/node_modules/electron\")")" --app apps/desktop --artifacts-dir /tmp/desktop-check'
#
# bind できるのは mc の箱のバインドの下（作業ツリー・/tmp）だけ。~/.cache などは道具箱のホームのボリュームに持つ。
# 箱のメモリの上限（クラス）の外で動くので重いビルドの逃がし先にもなるが、ホストの予算には数えられない。乱用しない。
set -euo pipefail

repo="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
image="t3code-fork-toolbox:local"
home_volume="t3code-fork-toolbox-home"
sdk_volume="t3code-fork-android-sdk"
gradle_volume="t3code-fork-gradle"

cmd_image() {
  docker build \
    --build-arg "NODE_VERSION=$(node -p "require('$repo/package.json').engines.node")" \
    --build-arg "PNPM_VERSION=$(node -p "require('$repo/package.json').packageManager.split('@')[1]")" \
    -t "$image" -f "$repo/scripts/fork/toolbox/Dockerfile" "$repo/scripts/fork/toolbox"
}

cmd_run() {
  [[ $# -gt 0 ]] || { echo "run の後にコマンドが要る" >&2; exit 2; }
  docker image inspect "$image" > /dev/null 2>&1 || cmd_image
  local workdir="$PWD"
  [[ "$workdir" == "$repo" || "$workdir" == "$repo"/* ]] || workdir="$repo"
  local tty=()
  [[ -t 0 && -t 1 ]] && tty=(-it)
  docker run --rm "${tty[@]}" -u 1000:1000 --network host \
    -v "$repo:$repo" -w "$workdir" \
    -v "$home_volume:/home/ubuntu" -v "$sdk_volume:/opt/android-sdk" -v "$gradle_volume:/opt/gradle-home" \
    -e HOME=/home/ubuntu -e CI="${CI:-1}" \
    "$image" bash -c 'export PATH="$0/node_modules/.bin:$PATH"; exec "$@"' "$repo" "$@"
}

case "${1:-}" in
  image) cmd_image ;;
  run) shift && cmd_run "$@" ;;
  *)
    sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'
    exit 2
    ;;
esac
