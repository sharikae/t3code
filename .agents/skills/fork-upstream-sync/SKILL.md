---
name: fork-upstream-sync
description: sharikae/t3code（fork）に上流 pingdotgg/t3code の安定版のタグを取り込む手順。「上流を取り込んで」「upstream に追従して」「新しい版に上げて」、上流の安定版（vX.Y.Z）が出たときに使う。夜間版・プレビューは取り込まない。
---

# 上流の安定版を取り込む

方針（なぜ安定版だけか・merge commit で入れる理由・fork の持ち場）は [docs/fork/README.md](../../../docs/fork/README.md) の
「ブランチと上流への追従」が正。ここは手順だけ。上流（pingdotgg）へは何も出さない。

## 1. 取り込む版を決める

```sh
git remote get-url upstream 2> /dev/null || git remote add upstream https://github.com/pingdotgg/t3code.git
git fetch upstream --tags
git describe --tags --abbrev=0 origin/main          # 今の土台
gh release list -R pingdotgg/t3code --exclude-pre-releases --limit 5   # 安定版
```

`origin/main` の土台より新しい安定版のうち一番新しいものを採る（途中の版を飛ばしてよい）。

## 2. 取り込みのブランチで merge する

```sh
git switch -c sync/upstream-vX.Y.Z origin/main
git merge --no-ff vX.Y.Z -m "chore(fork): 上流 vX.Y.Z を取り込む"
```

衝突したら:

- fork の持ち場（`docs/fork/`・`scripts/fork/`・`.claude/rules/`・`.agents/skills/fork-*`・`.github/workflows/fork-*`）は fork を採る
- 上流のファイルは**上流を採ってから fork の意図を当て直す**。当て直した箇所は docs/fork/README.md の「直した上流のファイル」と合っているか見る
- 上流がファイルを消した・移したのに fork が手を入れていた場合は、移った先へ当て直すか、要らなくなったなら表から消す
- 迷う衝突は解かずに止め、ファイルと両側の意図を報告する

## 3. 確かめる

```sh
scripts/fork/setup-runner.sh                       # vite-plus・Node・pnpm の版が変わっていれば入れ直す
vp run check:changed
scripts/fork/toolbox.sh run vp run build:desktop   # large の箱なら道具箱を通さなくてよい（デスクトップは道具箱が要る）
```

- fork の台本が上流の変化で壊れていないか: `scripts/fork/android.sh build`（モバイルの native が変わったとき）、
  skill `fork-runner-verify` の Web の手順で画面を 1 回撮る
- 上流が Node・pnpm・vite-plus・Expo SDK・Electron の版を上げていたら、docs/fork/README.md と `.claude/rules/fork.md` の記述を見直す

## 4. PR と後始末

```sh
git push -u origin sync/upstream-vX.Y.Z
gh pr create -R sharikae/t3code --base main --title "chore(fork): 上流 vX.Y.Z を取り込む" --body "<衝突と当て直し・確かめた結果>"
```

- **merge commit でマージする**（squash・rebase をしない。次の取り込みで同じ衝突が出る）
- マージ後、上流が新しく足したワークフローを止める（docs/fork/README.md の「CI」のコマンド。`fork-*` 以外で active のものを disable）
