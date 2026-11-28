# sharikae/t3code（fork）の運用

[pingdotgg/t3code](https://github.com/pingdotgg/t3code) の fork。mission-control（mc）のクライアント（Web・Mac アプリ・モバイル）に
作り替えるための土台で、mc の runner の claude がビルド・テスト・画面の確認をできるように整えてある。
上流の作りと作法は [AGENTS.md](../../AGENTS.md) が正で、ここには fork だけの決まりを書く。

- **public の fork。** GitHub は public なリポジトリの fork を private にできない。秘密は置かない（資格情報はリポジトリの外の Secrets / 台帳に）
- **上流へは何も出さない。** pingdotgg への PR・issue・コメントはしない。`gh` は fork のリポジトリが既定になっていても、
  PR の宛先を上流の親に推すことがあるので、`-R sharikae/t3code` を毎回付ける

## ブランチと上流への追従

- **`main` = 上流の安定版のタグ + fork の変更。** 今の土台は `v0.1.13`。夜間版（`-nightly`）・プレビュー（`-preview`）は追わない
  （上流の main は 1 日に数百コミット進む。公式のモバイルアプリとサーバーの互換も安定版で揃える）
- fork の変更は作業ブランチから `main` への PR で入れる。`main` の履歴は書き換えない（rebase・force push をしない）
- **取り込み**: 上流の安定版が出たら 2 週間以内に取り込む（公式アプリはストアで勝手に新しくなるので、離れすぎると繋がらなくなる）
  1. `git fetch upstream --tags` → `git switch -c sync/upstream-vX.Y.Z origin/main` → `git merge --no-ff vX.Y.Z`
  2. 衝突は「上流を採ってから fork の意図を当て直す」。fork の持ち場（下の表）は fork を採る
  3. `scripts/fork/setup-runner.sh` → `vp run check:changed` → 型検査とビルド（下の「どこで何ができるか」）→ 画面の確認
  4. `chore(fork): 上流 vX.Y.Z を取り込む` の PR を `main` へ。**merge commit で入れる**（squash すると次の取り込みで同じ衝突が出る）
  5. 上流が新しく足したワークフローを止める（下の「CI」）
  - 手順の細部は [fork-upstream-sync](../../.agents/skills/fork-upstream-sync/SKILL.md)
- **衝突を減らす作法**: fork の変更は fork の持ち場に寄せ、上流のファイルは小さく直す。上流のファイルを直したら下の表に足す
  （次の取り込みで衝突を見る場所の一覧になる）。上流のファイルの中は上流の言葉（英語）で書き、fork の持ち場は日本語で書く

### fork の持ち場

| パス                           | 中身                                                                                                      |
| ------------------------------ | --------------------------------------------------------------------------------------------------------- |
| `docs/fork/`                   | この文書                                                                                                  |
| `scripts/fork/`                | runner の準備（`setup-runner.sh`）・道具箱（`toolbox.sh`・`toolbox/Dockerfile`）・Android（`android.sh`） |
| `.claude/rules/`               | fork と mc の runner の作法（Claude Code が毎回読む）                                                     |
| `.agents/skills/fork-*/`       | fork の skills（`.claude/skills` は上流が `.agents/skills` へのリンクにしている）                         |
| `.github/workflows/fork-*.yml` | fork の CI                                                                                                |

### 直した上流のファイル

| ファイル     | 何を・なぜ |
| ------------ | ---------- |
| （まだ無い） |            |

## どこで何ができるか

| 作業                                                 | mc の runner（Linux）                                     | macOS（実機・CI）                                      | クラウド（EAS）                                       |
| ---------------------------------------------------- | --------------------------------------------------------- | ------------------------------------------------------ | ----------------------------------------------------- |
| 依存・型検査・lint・単体テスト                       | ○ `setup-runner.sh` → `vp run check:changed`              | ○                                                      | -                                                     |
| server・web のビルド                                 | ○（**large** の箱。medium の 4 GiB では落ちる）           | ○                                                      | -                                                     |
| web の起動と画面の確認                               | ○ `vp run dev` + Playwright（skill `fork-runner-verify`） | ○                                                      | -                                                     |
| web の browser テスト（実 Chromium）                 | ○                                                         | ○                                                      | -                                                     |
| デスクトップのビルド・Linux 版の起動の確認・AppImage | ○ 道具箱（`toolbox.sh run vp run build:desktop` など）    | ○                                                      | -                                                     |
| Mac の .app / .dmg（未署名）                         | ×                                                         | ○ `vp run dist:desktop:dmg` / CI の `fork-ci` の macOS | -                                                     |
| Mac の署名・公証                                     | ×                                                         | ○（Developer ID の証明書と公証の鍵）                   | -                                                     |
| モバイルの型検査・単体テスト・Metro                  | ○                                                         | ○                                                      | -                                                     |
| Android の dev client のビルド                       | ○ 道具箱（`android.sh build`。初回 15〜30 分）            | ○                                                      | ○ `eas build -p android`                              |
| Android のエミュレータ                               | ○ KVM を docker で渡せるホスト（`android.sh emulator`）   | ○                                                      | -                                                     |
| iOS のビルド・シミュレータ                           | ×                                                         | ○（Xcode 27.1・macOS 26。`eas.json` の image と同じ）  | ○ `eas build -p ios`（実機の配布は Apple の資格情報） |
| iOS・Android の実機                                  | ×（USB が無い）                                           | ○                                                      | ○（内部配布・TestFlight・Play の内部テスト）          |

- runner の箱は使い捨てで、docker のイメージ・ボリュームもセッションの終わりに mc が片付ける。道具箱と Gradle・SDK の
  キャッシュはセッションごとに作り直しになる（初回の時間は毎回かかる）
- 上流の skills の `test-t3-app`・`test-t3-mobile` は T3 Code の中で動く道具（Browser・Device のパネル）が前提で、mc の runner には無い。
  runner では [fork-runner-verify](../../.agents/skills/fork-runner-verify/SKILL.md) を使う

## CI

- 上流のワークフローは Blacksmith（有料の外部 runner）と上流の秘密を前提にしていて、fork では動かない
  （`runs-on: blacksmith-*` のジョブは runner が見つからず待ち続ける）。**fork では上流のワークフローを止め、`fork-*.yml` だけを動かす**:
  ```sh
  gh workflow list -R sharikae/t3code --all --json name,path,state \
    --jq '.[] | select((.path | test("/fork-")) | not) | select(.state == "active") | .path' \
    | xargs -r -n1 gh workflow disable -R sharikae/t3code
  ```
- `fork-ci.yml`: push と PR で Linux（`ubuntu-24.04`）の型検査とビルド。手動の起動（`workflow_dispatch` の `macos`）で
  macOS（`macos-26`。Apple Speech の補助に Xcode 26 以降が要る）の未署名の .dmg を作って成果物に残す
- **費用**: public のリポジトリは GitHub ホストの標準の runner（Linux・macOS とも）が無料で、分数の上限も無い
  （larger runner は有料）。private にした場合の単価（2026-01 の改定後）は Linux 2-core が 1 分 $0.006、macOS の標準が 1 分 $0.062
  （Linux の約 10 倍。Free プランの無料枠は月 $12 ぶん）
- 組織（例: marvle）の課金の上限は組織のリポジトリにだけ効く。この fork は個人のアカウントの public なリポジトリなので影響しない

## 配布の段で要ること

[TRADEMARK.md](../../TRADEMARK.md) により、fork を配るなら T3 Code の名前・ロゴ・アイコンを差し替え、非公式であることを示す。
今は作業用で配らないので差し替えていない。配る前にまとめて直すもの:

- アプリの名前・アイコン・スプラッシュ（`assets/`・`apps/desktop`・`apps/mobile/app.config.ts`）と「非公式」の表示
- 識別子: Mac の bundle ID・モバイルの bundle ID / applicationId（`com.t3tools.*`）・URL スキーム（`t3code*://`）・ユニバーサルリンクのドメイン
- 更新の配信元（デスクトップの `feedUrl`・管理ポリシー）、Expo の owner / project ID と EAS の update の channel
- 上流のクラウド（T3 Connect・Clerk・テレメトリ）の鍵と宛先。使わないものはポリシーで止める
- 署名: Mac は Developer ID Application の証明書と公証、iOS は App Store Connect、Android はアップロード鍵
