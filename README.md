# go-template

> The template for a new akira-toriyama repository that holds a command-line tool in Go.

It holds a complete tool that does nothing yet, under the placeholder name `go-template`: it prints its help and its
version, and answers every other argument with an error. It has no dependency. It builds, passes its tests and runs in
CI as it is. This repository releases nothing: its `release.yml` skips its jobs here.

## Make a new tool

The steps are for a tool called foo.

1. Create the repository. Its first CI runs pass, and they draft no release. The description is also the one that the
   Homebrew cask shows, and a repository without one cannot build a release.

   ```sh
   gh repo create akira-toriyama/foo --public --template akira-toriyama/go-template --clone \
     --description "Count the words of each input line"
   cd foo
   ```

2. Put the name and the description in, and push. The script writes the description into the README, the help and
   `flake.nix`. It stops when this template's own check is red or old. In that case, repair the template first.

   ```sh
   ./template/init.sh foo "Count the words of each input line"
   sh scripts/check.sh
   git commit -m ':tada:(cli)= start foo from the template'
   git push
   ```

3. Add the repository to [`repos.toml`](https://github.com/akira-toriyama/.github/blob/main/repos.toml) with a pull
   request to `.github`. The merge starts the run that sets the repository's basic settings. Then start the run that
   brings the standard files and the secrets, among them the key for writing to the Homebrew tap:

   ```toml
   [repos.foo]
   codeql = ["go"]
   immutable-releases = true
   ```

   ```sh
   gh workflow run fleet-sync.yml -R akira-toriyama/.github -f only-repo=foo -f dry-run=false
   ```

4. Make the settings that no run makes. The script is in a checkout of `.github`, and
   [Recommended repo settings](https://github.com/akira-toriyama/.github/blob/main/docs/repo-settings.md) says what each
   flag sets. The script requires the checks that every repository of the fleet has. The second command adds the six of
   a Go tool.

   ```sh
   ONLY=foo APPLY=1 WITH_PROTECTION=1 WITH_TOKEN_FLIP=1 WITH_IMMUTABLE=1 ./scripts/apply-repo-settings.sh
   gh api -X POST repos/akira-toriyama/foo/branches/main/protection/required_status_checks/contexts \
     -f 'contexts[]=ci / test (ubuntu-latest)' -f 'contexts[]=ci / test (macos-latest)' \
     -f 'contexts[]=extras (ubuntu-latest)' -f 'contexts[]=extras (macos-latest)' \
     -f 'contexts[]=scan / govulncheck' -f 'contexts[]=zizmor / zizmor'
   gh repo edit akira-toriyama/foo --enable-merge-commit=false --enable-rebase-merge=false
   ```

5. Create the repository's reserved epics on the task board:

   ```sh
   projects epic provision -r akira-toriyama/foo
   ```

6. To have the command on the PATH of a Mac that dotfiles sets up, add this line to
   `home/modules/packages.nix` there. The command then builds the `main` of the local clone when that has moved.

   ```nix
   (sourceBuiltCLI { name = "foo"; })
   ```

### The release and the tap

A push to `main` with a commit that raises the version makes `release.yml` draft the next release and attach the
archives, `checksums.txt` and the Homebrew cask to it. Publishing that draft is the release, and `update-tap.yml` then
writes the cask to [homebrew-tap](https://github.com/akira-toriyama/homebrew-tap). The first release needs nothing more
than the later ones, and nobody edits the tap.

[go-release](https://github.com/akira-toriyama/.github/blob/main/docs/go-release.md) says how to check and publish a
draft, and what to do when a run fails.

### Its first dependency

`vendorHash` in `flake.nix` is `null` while the tool has no dependency. The script that computes the hash is a standard
file of fleet-sync, which brings it only once `go.sum` is on `main`. So copy it the first time, from a checkout of
`.github` beside the new repository. Import the module in the code first, because `go mod tidy` drops one that nothing
imports:

```sh
go get <module>
go mod tidy
git add -A    # nix reads only the files that git knows
cp ../.github/fleet/repin-vendorhash.sh scripts/
sh scripts/repin-vendorhash.sh
```

The comment at the top of `flake.nix` says that there is no dependency: rewrite it in the same commit.

### Subcommands

The tool parses its flags by hand. A tool with subcommands uses [cobra](https://github.com/spf13/cobra), in the form of
[`internal/cli` in cifail](https://github.com/akira-toriyama/cifail/tree/main/internal/cli).

## Development

```sh
sh scripts/check.sh                   # build / vet / gofmt / test -race / lint / smoke
nix build                             # the same tool, built by flake.nix
nix develop                           # optional: go, golangci-lint, govulncheck
./template/drift.sh                   # compare the template with the tools in use
glyph lint --range origin/main..HEAD  # before pushing: the check CI runs
```

Commits follow the fleet
[commit convention](https://github.com/akira-toriyama/.github/blob/main/CONTRIBUTING.md);
this repository's `glyph.toml` is its machine-readable form.

## How it is kept working

[`template.yml`](.github/workflows/template.yml) runs on every pull request and once a week. It makes a new tool out of
this repository, checks it and builds it with nix, and it builds the files of a release without attaching them. On
`main` it also runs glyph's part of the release without writing a draft, and compares the template with the tools in
use.

- **A red run** is mailed by GitHub, and it stops `init.sh`. The repair is a pull request here.
- **A red `drift`** lists lines that every tool has and the template does not, or that the template has and no tool
  does, and a Go version older than the newest one in use. Make the template follow the tools.
- **The weekly run depends on fleet-sync.** GitHub stops the schedule of a public repository that has had no activity
  for
  [60 days](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#schedule).
  The commits of fleet-sync are what keeps this one going, so do not take this repository out of it (`skip-fleet-sync`
  in `repos.toml`). If the schedule stops all the same, `init.sh` stops after 14 days without a run.

## License

[MIT](LICENSE)
