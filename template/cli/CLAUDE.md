# CLAUDE.md — go-template

go-template は Go の CLI。何をするかは [README.md](README.md) に、使い方の契約は `go-template --help` にある。

## 最初に読む

- task は furrow の board（private の [akira-toriyama/projects](https://github.com/akira-toriyama/projects)）にある。
  GitHub の issue は使わない。

## 配置（依存の向き: cmd → cli → version。version は repo の中の何も import しない）

- `cmd/go-template/main.go` — `os.Exit(cli.Execute())` だけ。
- `internal/cli` — 引数、stream、エラーの形、exit code の契約。exit code と `kind` は定数で、`go-template --help` が
  その定数から出す。
- `internal/version` — build の版（ldflags で注入し、無ければ Go が binary に埋めた module の版か VCS の stamp）。
- `flake.nix` — source からの `nix run`（版は `dev` と答える）と、道具の揃った `nix develop`。

層の契約の正本は、各 package の冒頭の doc comment。

## 規約

- 確認は `sh scripts/check.sh`。CI との違いは、その冒頭のコメントにある。binary の確認は `scripts/smoke.sh` に
  足す。`check.sh` と `build.yml` の両方がそれを呼ぶ。
- `go.mod` か `go.sum` を変えたら、`flake.nix` の `vendorHash` も直す。直す script は hub の
  [fleet/repin-vendorhash.sh](https://github.com/akira-toriyama/.github/blob/main/fleet/repin-vendorhash.sh) で、
  `go.sum` が `main` に入った後は、fleet-sync が `scripts/` に配る。
- テストは stdlib だけで書く（testify も `t.Parallel()` も使わない）。
- commit の規約は [CONTRIBUTING.md](https://github.com/akira-toriyama/.github/blob/main/CONTRIBUTING.md) と
  `glyph.toml`。push の前に `glyph lint --range origin/main..HEAD` をかける。
- hub の `.github` repo の fleet-sync が配るファイルは編集しない。次の実行で上書きされる。一覧は
  [fleet-sync.yml](https://github.com/akira-toriyama/.github/blob/main/.github/workflows/fleet-sync.yml) の `MANIFEST=` の
  行にあり、ほかに `.github/dependabot.yml` も配る。workflow のうち `build.yml`・`govulncheck.yml`・`release.yml`・
  `update-tap.yml` は、この repo のもの。
- release は、`main` への push のたびに `release.yml` が作り直す draft を公開すること。tag は、公開のときに GitHub が
  作る。人間が承認するまで公開しない。確かめ方と公開の手順の正本は、hub の
  [docs/go-release.md](https://github.com/akira-toriyama/.github/blob/main/docs/go-release.md)。

文書は、fleet の
[doc-consistency policy](https://github.com/akira-toriyama/.github/blob/main/docs/doc-consistency-policy.md) に従う。
