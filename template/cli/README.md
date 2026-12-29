# go-template

> A command-line tool that does nothing yet

## Install

```sh
brew install akira-toriyama/tap/go-template
# or
go install github.com/akira-toriyama/go-template/cmd/go-template@latest
# or without installing it
nix run github:akira-toriyama/go-template -- --version
```

The last two build from source. `go install` reports the version that it installed, and `nix run` reports `dev`.

Each [release](https://github.com/akira-toriyama/go-template/releases) has archives for Linux and macOS (amd64 and
arm64) and `checksums.txt`. To check that an archive was built by a workflow of this repository, run
`gh attestation verify <archive> --repo akira-toriyama/go-template`.

## The contract is `go-template --help`

It lists the flags, the form of an error and the exit codes of the build you have.

## Development

```sh
sh scripts/check.sh                   # build / vet / gofmt / test -race / lint / smoke
nix build                             # the same tool, built by flake.nix
nix develop                           # optional: go, golangci-lint, govulncheck
glyph lint --range origin/main..HEAD  # before pushing: the check CI runs
```

Commits follow the fleet
[commit convention](https://github.com/akira-toriyama/.github/blob/main/CONTRIBUTING.md);
this repository's `glyph.toml` is its machine-readable form.

## License

[MIT](LICENSE)
