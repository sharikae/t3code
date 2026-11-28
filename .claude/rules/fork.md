# fork（sharikae/t3code）と mc の runner の作法

上流の作法は AGENTS.md がそのまま効く。ここは fork と、mission-control（mc）の runner で動くときの差分だけ。
方針の正は `docs/fork/README.md`（ブランチ・上流の取り込み・どこで何ができるか・CI・配布の段で要ること）。

## fork

- このリポジトリは `pingdotgg/t3code` の **public な fork**（`origin` = `sharikae/t3code`、`upstream` = pingdotgg）。
  **上流へ PR・issue・コメントを出さない。** `gh` は `-R sharikae/t3code` を毎回付ける（fork では PR の宛先が上流の親になりうる）
- PR は AGENTS.md のとおり頼まれたときだけ。宛先は `sharikae/t3code` の `main`。`main` の履歴は書き換えない
- `main` は上流の安定版のタグ + fork の変更。上流の取り込みは skill `fork-upstream-sync`
- fork の変更は fork の持ち場（`docs/fork/`・`scripts/fork/`・`.claude/rules/`・`.agents/skills/fork-*`・`.github/workflows/fork-*`）に寄せる。
  上流のファイルを直したら `docs/fork/README.md` の「直した上流のファイル」に足す。上流のファイルの中は英語、fork の持ち場は日本語で書く
- 秘密をリポジトリに書かない（public）。T3 の名前・アイコンは配布の段までそのまま（TRADEMARK.md の差し替えは配布の段でまとめて）

## mc の runner で動くとき

- 箱は Linux（Debian 13）の使い捨てコンテナで、**sudo が無い**（apt は使えない）。docker はある（ホストの docker。bind できるのは
  作業ツリーと `/tmp` の下だけ）。KVM は箱に無いが `docker run --device /dev/kvm` で兄弟コンテナへ渡せる
- 準備は `scripts/fork/setup-runner.sh`（vite-plus が Node 26・pnpm 12 を揃える）→ 使うシェルで `. ~/.config/vite-plus/env`
- **箱の大きさ**: web のビルド・dev サーバー・pre-commit の knip は 4 GiB（medium）で OOM になる。large で起こす。小さい箱では `scripts/fork/toolbox.sh run <コマンド>`
- 箱に無い道具（C/C++ のコンパイラ・libsecret・Xvfb・Rust・JDK・Android SDK）が要るもの —— デスクトップのビルドと起動の確認、AppImage、
  Android、mobile の `t3-highlights` のテスト（`c++` でホストに C++ をビルドして流す）—— は道具箱（`scripts/fork/toolbox.sh`・
  `scripts/fork/android.sh`）で流す。mobile のテストを全部流すなら `scripts/fork/toolbox.sh run vp run --filter @t3tools/mobile test`
- 画面の確認は skill `fork-runner-verify`（上流の `test-t3-app`・`test-t3-mobile` の Browser・Device のパネルは runner に無い）
- Mac の .app / .dmg・署名・公証、iOS のビルドとシミュレータは runner ではできない。macOS（CI の `fork-ci` の macOS ジョブか Mac の実機）へ回す
- 道具箱のイメージ・ボリュームはセッションの終わりに mc が片付ける（次のセッションは作り直し）
