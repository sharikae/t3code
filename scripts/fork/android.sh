#!/usr/bin/env bash
# Linux の runner で Android の dev client をビルドし、KVM のエミュレータで動かす。
# 箱に JDK・Android SDK・KVM が無く sudo も無い前提で、道具は docker の兄弟コンテナ（scripts/fork/toolbox/Dockerfile）に置く。
#
#   scripts/fork/android.sh build [abi]           dev client の APK を作る（既定 x86_64。初回 15〜30 分）
#   scripts/fork/android.sh emulator              エミュレータを起こして起動を待つ（KVM が要る）
#   scripts/fork/android.sh install [apk]         APK を入れる（既定は build の出力）
#   scripts/fork/android.sh open <url>            URL を開く（dev client を Metro へ繋ぐ URL など）
#   scripts/fork/android.sh pair <serverPort> [baseDir]
#                                                 dev サーバーとペアリングする（baseDir は dev の --home-dir。既定 .t3/dev-home）
#   scripts/fork/android.sh screenshot <out.png>  画面を PNG で保存する
#   scripts/fork/android.sh adb <引数…>           エミュレータのコンテナの中で adb を打つ
#   scripts/fork/android.sh stop                  エミュレータを止める
#
# 作業ツリーは同じ絶対パスで bind する（mc の runner は docker の中継が bind 元をホストのパスへ読み替える）。
# エミュレータは --network host で動くので、エミュレータの中の 10.0.2.2 が箱の 127.0.0.1（Metro・dev サーバー）に届く。
set -euo pipefail

repo="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
image="t3code-fork-toolbox:local"
emulator_name="t3code-fork-emulator"
sdk_volume="t3code-fork-android-sdk"
gradle_volume="t3code-fork-gradle"
system_image="${T3_FORK_ANDROID_SYSTEM_IMAGE:-system-images;android-36;google_apis;x86_64}"
default_apk="$repo/apps/mobile/android/app/build/outputs/apk/debug/app-debug.apk"

ensure_image() {
  docker image inspect "$image" > /dev/null 2>&1 || "$repo/scripts/fork/toolbox.sh" image
}

cmd_build() {
  local abi="${1:-x86_64}"
  ensure_image
  # prebuild は apps/mobile/android（追跡しないディレクトリ）を作り直す。
  # Expo の既定のヒープ（2 GiB）では RN 0.88 の R8 と Kotlin のコンパイルが足りないので後ろに足して上書きする。
  docker run --rm -u 1000:1000 \
    -v "$repo:$repo" -w "$repo/apps/mobile" \
    -v "$sdk_volume:/opt/android-sdk" -v "$gradle_volume:/opt/gradle-home" \
    -e APP_VARIANT=development -e EXPO_NO_GIT_STATUS=1 -e CI=1 -e HOME=/home/ubuntu \
    "$image" bash -c "
      set -euo pipefail
      node_modules/.bin/expo prebuild --clean --platform android --no-install
      printf '\norg.gradle.jvmargs=-Xmx6g -XX:MaxMetaspaceSize=1g\n' >> android/gradle.properties
      cd android
      ./gradlew app:assembleDebug -PreactNativeArchitectures=$abi --no-daemon --console=plain
    "
  echo "apk: $default_apk"
}

emu() {
  docker exec "$emulator_name" "$@"
}

# adb shell は引数をつないで端末の sh へ 1 行で渡す。URL の & や ? を端末の sh に解釈させないよう単一引用符で括る
remote_quote() {
  local q="'\\''"
  printf "'%s'" "${1//\'/$q}"
}

cmd_open() {
  emu adb shell "am start -a android.intent.action.VIEW -d $(remote_quote "$1")"
}

# ペアリングの URL（使い切りの token 入り）は画面にもログにも出さず、deep link にしてそのまま開く。
# 作るのは箱の node（setup-runner.sh の後で . ~/.config/vite-plus/env を読んだシェル）
cmd_pair() {
  local port="$1" base_dir out pair link
  base_dir="$(realpath -m "${2:-$repo/.t3/dev-home}")"
  if ! out="$(cd "$repo" && T3CODE_PORT="$port" node apps/server/src/bin.ts auth pairing create \
    --base-dir "$base_dir" --base-url "http://10.0.2.2:$port" --ttl 15m --label agent-mobile 2>&1)"; then
    sed 's/token=[^&[:space:]]*/token=<redacted>/g' <<< "$out" | tail -5 >&2
    echo "ペアリングの URL を作れない（baseDir が dev サーバーの --home-dir と同じか確かめる）" >&2
    exit 1
  fi
  pair="$(sed -n 's/^Pair URL: //p' <<< "$out" | tail -1)"
  [[ -n "$pair" ]] || { echo "auth pairing create の出力に Pair URL が無い" >&2; exit 1; }
  link="$(PAIRING_URL="$pair" node -e 'process.stdout.write("t3code-dev://connections/new?" + new URLSearchParams({ pairingUrl: process.env.PAIRING_URL, autoConnect: "1" }))')"
  cmd_open "$link" > /dev/null
  echo "opened the pairing route for http://10.0.2.2:$port"
}

cmd_emulator() {
  ensure_image
  if docker ps --format '{{.Names}}' | grep -qx "$emulator_name"; then
    echo "already running: $emulator_name"
  else
    local kvm_gid
    if ! kvm_gid="$(docker run --rm --device /dev/kvm --entrypoint stat "$image" -c %g /dev/kvm 2> /dev/null)"; then
      echo "このホストの docker は /dev/kvm を渡せない。エミュレータは KVM のある runner ホストか、クラウドのビルド（EAS）で。" >&2
      exit 1
    fi
    docker run -d --name "$emulator_name" --device /dev/kvm --group-add "$kvm_gid" --network host -u 1000:1000 \
      -v "$repo:$repo" -v "$sdk_volume:/opt/android-sdk" -e HOME=/home/ubuntu \
      "$image" bash -c "
        set -euo pipefail
        sdkmanager --install emulator '$system_image' > /dev/null
        echo no | avdmanager create avd -n t3 -k '$system_image' -d pixel_7 --force > /dev/null
        exec emulator -avd t3 -no-window -no-audio -no-boot-anim -no-snapshot -no-metrics \
          -gpu swiftshader_indirect -memory 4096
      " > /dev/null
  fi
  echo "waiting for boot (初回は system image の取得込みで 5〜10 分)…"
  local deadline=$((SECONDS + 900))
  until emu adb wait-for-device shell getprop sys.boot_completed 2> /dev/null | grep -q 1; do
    if ! docker ps --format '{{.Names}}' | grep -qx "$emulator_name"; then
      docker logs --tail 40 "$emulator_name" >&2 || true
      echo "エミュレータのコンテナが落ちた（上がログ）" >&2
      exit 1
    fi
    if ((SECONDS > deadline)); then
      echo "起動が 15 分で終わらない（docker logs $emulator_name を見る）" >&2
      exit 1
    fi
    sleep 5
  done
  echo "booted: $(emu adb devices | sed -n 2p)"
}

case "${1:-}" in
  build) cmd_build "${2:-}" ;;
  emulator) cmd_emulator ;;
  install) emu adb install -r "${2:-$default_apk}" ;;
  open) cmd_open "${2:?url が要る}" ;;
  pair) cmd_pair "${2:?dev サーバーの serverPort が要る}" "${3:-}" ;;
  screenshot) emu adb exec-out screencap -p > "${2:?出力先の .png が要る}" && echo "saved: $2" ;;
  adb) shift && emu adb "$@" ;;
  stop) docker rm -f "$emulator_name" > /dev/null && echo "stopped" ;;
  *)
    sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'
    exit 2
    ;;
esac
