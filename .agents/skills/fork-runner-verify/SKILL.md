---
name: fork-runner-verify
description: mc の runner（Linux の使い捨てコンテナ。sudo なし・docker あり）で t3code の web・デスクトップ・Android を起動して画面で確かめる手順。runner で「画面を見て確かめる」「dev サーバーを起こす」「Electron を Linux で起動する」「Android の dev client を作る・エミュレータで開く」ときに使う。上流の test-t3-app / test-t3-mobile は T3 Code の中の Browser・Device のパネルが前提で、runner には無いのでこちらを使う。
---

# runner で画面を確かめる

準備は `scripts/fork/setup-runner.sh`（済んでいれば数秒）→ 使うシェルで `. ~/.config/vite-plus/env`。
上流の [AGENTS.md](../../../AGENTS.md) の「三つの自傷」（名前で kill しない・`~/.t3/userdata` に触れない・`VITE_HTTP_URL` を設定しない）はここでも守る。

## 箱の大きさ

- **large（8 GiB）の箱で動かす。** medium（4 GiB）では web のビルドも dev サーバーも OOM で落ちる（`/sys/fs/cgroup/memory.events` の `oom_kill`）
- 箱が小さいときは、同じコマンドを道具箱で流す（`scripts/fork/toolbox.sh run <コマンド>`。docker の兄弟コンテナで、箱のメモリの上限の外）。
  道具箱は `--network host` なので、中で起こしたサーバーには箱から `localhost` で届く。
  道具箱の `/tmp` は箱の `/tmp` と別物なので、箱と道具箱で共有するもの（dev の `--home-dir` など）は作業ツリーの中に置く。
  道具箱に gh は無く、サーバーのログに GitHub の資格情報が無いというエラーが出るが、画面の確認には関係ない

## Web

1. dev サーバーをハーネスのバックグラウンドで起こし、出力をファイルへ落とす:
   `vp run dev --home-dir "$PWD/.t3/dev-home" > /tmp/t3-dev.log 2>&1`（`.t3/` は追跡しない）
   ポートは `[dev-runner] … serverPort=… webPort=…` の行、ペアリングは `pairingUrl:` の行から読む（URL の token は使い切り。ログやチャットへ貼らない）
2. 画面を撮る:
   ```sh
   url=$(sed -n 's/^  pairingUrl: //p' /tmp/t3-dev.log | tail -1)
   node .agents/skills/fork-runner-verify/scripts/web-check.mjs "$url" --out /tmp/t3-web.png --wait 30000
   ```
   dev の初回は変換に 20〜30 秒かかる（短いとスプラッシュが撮れる）。出力の `problems` にコンソールのエラー・失敗した要求が並ぶ。
   PNG は Read で見る。`--mobile` で Pixel 7 の幅、`--eval` でページの中の式を評価する
3. token を使い切ったら新しく作る（同じ `--base-dir` で）:
   `T3CODE_PORT=<serverPort> node apps/server/src/bin.ts auth pairing create --base-dir "$PWD/.t3/dev-home" --base-url http://localhost:<webPort> --ttl 15m`
   の `Pair URL:` の行
4. 有料のモデルを使わずに turn を描かせるには Replay を使う:
   `node apps/server/src/bin.ts thread start --base-dir "$PWD/.t3/dev-home" --provider devReplay --model showcase <project> "go"`
5. 操作の多い確認は、同じ Playwright（`createRequire` で `apps/web` から `playwright` を読む。web-check.mjs が手本）で台本を書いて流す
6. 止めるのは自分で起こしたものだけ（ハーネスのバックグラウンドの停止か、`ss -H -ltnp` で自分のポートの持ち主を確かめて）。
   道具箱で起こしたなら `docker ps --filter ancestor=t3code-fork-toolbox:local` のコンテナを `docker stop`

## デスクトップ（Electron）

Linux のシークレットの補助（libsecret）と Xvfb が箱に無いので、道具箱で流す:

```sh
scripts/fork/toolbox.sh run vp run build:desktop
scripts/fork/toolbox.sh run node apps/desktop/scripts/verify-preload-bundle.mjs
scripts/fork/toolbox.sh run bash -c 'xvfb-run -a node scripts/smoke-desktop-app.ts \
  --executable "$(node -p "require(\"./apps/desktop/node_modules/electron\")")" \
  --app apps/desktop --artifacts-dir "$PWD/.t3/desktop-launch-check"'
scripts/fork/toolbox.sh run vp run dist:desktop:linux   # AppImage（release/ に出る）
```

起動の確認は上流の CI と同じ台本（seed したスレッドを開いて描画を確かめる）。成果物の置き場は作業ツリーの中（`.t3/` は追跡しない）にすると箱から読める。
Mac の .app / .dmg・署名・公証は Linux ではできない（[docs/fork/README.md](../../../docs/fork/README.md) の「どこで何ができるか」）。

## Android

```sh
scripts/fork/android.sh build        # dev client の APK（x86_64）。初回は SDK・NDK の取得込みで 15〜30 分
scripts/fork/android.sh emulator     # KVM のエミュレータを起こして起動を待つ
scripts/fork/android.sh install      # build の APK を入れる
```

- Metro は箱で起こす: `cd apps/mobile && vp run dev:client`（ハーネスのバックグラウンドで）。小さい箱では道具箱で:
  `cd apps/mobile && ../../scripts/fork/toolbox.sh run bash -c 'APP_VARIANT=development node_modules/.bin/expo start --dev-client --scheme t3code-dev --port 8081'`。
  エミュレータは `--network host` なので、中の `10.0.2.2` が箱の `127.0.0.1` に届く
- dev client を Metro へ繋ぐ:
  `scripts/fork/android.sh open 't3code-dev://expo-development-client/?url=http%3A%2F%2F10.0.2.2%3A8081&disableAutoLaunch=1&disableFab=1'`。
  初回のバンドルは 1 分ほど（Metro のログの `Android Bundled`）。`disableAutoLaunch=1&disableFab=1` で開発メニューの案内と浮きボタンが出ない
- バックエンドへ繋ぐ: `scripts/fork/android.sh pair <serverPort>`（`<serverPort>` は Web の手順 1 のログの値。`--home-dir` を変えたら 2 つ目の引数に渡す）。
  `http://10.0.2.2:<serverPort>` のペアリングの URL を作り、token を出さずに `t3code-dev://connections/new?…&autoConnect=1` で開く。
  繋がるとホームにサーバーのスレッドが並ぶ。繋ぎ直すなら `scripts/fork/android.sh adb shell pm clear com.t3tools.t3code.dev` で未接続に戻す
- 画面: `scripts/fork/android.sh screenshot /tmp/t3-android.png` → Read で見る。操作は `scripts/fork/android.sh adb shell input …`
- 終わったら `scripts/fork/android.sh stop`
- `/dev/kvm` を渡せないホストではエミュレータは動かない（`emulator` がそう言って止まる）。そのときは APK のビルドまでにして、
  実機・クラウドで確かめる

iOS はビルドもシミュレータも macOS が要る。
