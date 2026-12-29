#!/bin/bash
# Count the places in which this template has drifted from the tools in use.
#
#   ./template/drift.sh
#
# The tools are the owner's public repositories, not archived and not forks, that
# have a go.mod at the root, a cmd/<name of the repository>/main.go and a
# published release. Each file is compared as a set of lines, in which comments,
# blank lines and indentation do not count and a tool's name reads as go-template.
# A line is drift when it is one of these:
#
#   missing  every tool has it, and the template does not
#   extra    the template has it, and no tool does
#
# So a difference between two tools is never drift, and a change that reaches
# every tool is. Extra lines are looked for only in the files that hold no value
# of one tool. A tool without one of the files is left out for that file.
#
# The commit or the vX.Y.Z that an action or a reusable workflow is pinned to does
# not count: Dependabot and the hub's glyph-pin-rewrite move it in each repository,
# and the pull requests are merged days apart.
#
# release.yml and update-tap.yml are compared only with the tools that have an
# update-tap.yml: the release.yml of the others has another form. While there is
# one such tool, missing lines are not counted, because they could be that tool's
# own. The text of install-notes is never compared.
#
# Of go.mod, only the two versions are compared:
#
#   behind   the template's is older than the newest one in use
#
# The last line of the output is "drift: N". Exits 0 when N is 0, and 1 when it is
# not. Exits 2 without that line when it cannot tell: a tool could not be read, or
# fewer than two tools have a file (none, for release.yml and update-tap.yml).

set -euo pipefail
export LC_ALL=C

owner=akira-toriyama
self=go-template

fail() {
    printf 'drift.sh: %s\n' "$1" >&2
    exit 2
}

cd "$(dirname "${BASH_SOURCE[0]}")/.."
work="$(mktemp -d "${TMPDIR:-/tmp}/drift.XXXXXX")" || fail "cannot make a temporary folder"
trap 'rm -rf "$work"' EXIT

# Write the sorted set of the compared lines of file $2, in the tree $1 of tool
# $3, to $4. The name counts only as a whole word: pare is not in "prepare".
extract() {
    [ -f "$1/$2" ] || return 1
    name="$3" self="$self" perl -ne '
        if (defined $notes) {
            next if /^\s*$/ or /^( *)/ && length $1 > $notes;
            undef $notes;
        }
        $notes = length $1 if /^( *)install-notes:/;
        s/\s#\s.*//;
        s/^\s+|\s+$//g;
        next if $_ eq "" || m{^(#|//)};
        s/\@([0-9a-f]{40}|v\d+\.\d+\.\d+)$//;
        s/(?<![A-Za-z0-9])\Q$ENV{name}\E(?![A-Za-z0-9])/$ENV{self}/g;
        print "$_\n"' "$1/$2" >"$4.raw" || fail "cannot read the $2 of $3"
    sort -u "$4.raw" >"$4"
}

# shellcheck disable=SC2016 # the variables are those of GraphQL and jq
gh api graphql --paginate -f owner="$owner" -f query='
    query($owner: String!, $endCursor: String) {
        repositoryOwner(login: $owner) {
            repositories(first: 100, after: $endCursor, ownerAffiliations: OWNER,
                         privacy: PUBLIC, isFork: false, isArchived: false) {
                pageInfo { hasNextPage endCursor }
                nodes {
                    name
                    latestRelease { tagName }
                    module: object(expression: "HEAD:go.mod") { oid }
                    commands: object(expression: "HEAD:cmd") {
                        ... on Tree { entries { name object { ... on Tree { entries { name } } } } }
                    }
                }
            }
        }
    }' --jq '.data.repositoryOwner.repositories.nodes[]
        | select(.latestRelease and .module)
        | .name as $name
        | select(any(.commands.entries[]?;
            .name == $name and any(.object.entries[]?; .name == "main.go")))
        | .name' >"$work/names" || fail "cannot list the repositories of $owner"

tools=''
while IFS= read -r repo; do
    [ "$repo" != "$self" ] || continue
    mkdir -p "$work/tree/$repo"
    gh api "repos/$owner/$repo/tarball" </dev/null >"$work/tarball" ||
        fail "cannot read $owner/$repo"
    tar -xzf "$work/tarball" -C "$work/tree/$repo" --strip-components 1 ||
        fail "cannot unpack $owner/$repo"
    tools="$tools $repo"
done <"$work/names"
printf 'compared with:%s\n' "${tools:- no tool}"

drift=0
report() {
    local line
    while IFS= read -r line; do
        printf '%s  %s  %s\n' "$1" "$2" "$line"
        drift=$((drift + 1))
    done
}

# compare <file> [extra]: look for missing lines, and with "extra" for extra ones.
# It needs $least tools that have the file.
least=2
compare() {
    local repo count=0 mine="$1"
    # init.sh puts it in its place in a new tool.
    [ "$1" != .github/workflows/update-tap.yml ] || mine=template/cli/update-tap.yml
    extract . "$mine" "$self" "$work/template" || fail "the template has no $mine"
    : >"$work/any"
    for repo in $tools; do
        if ! extract "$work/tree/$repo" "$1" "$repo" "$work/tool"; then
            printf 'left out: %s has no %s\n' "$repo" "$1"
            continue
        fi
        if [ "$count" = 0 ]; then
            cp "$work/tool" "$work/all"
        else
            comm -12 "$work/all" "$work/tool" >"$work/both"
            mv "$work/both" "$work/all"
        fi
        cat "$work/tool" >>"$work/any"
        count=$((count + 1))
    done
    [ "$count" -ge "$least" ] || fail "only $count tool(s) to compare $1 with"

    if [ "$count" -ge 2 ]; then
        comm -23 "$work/all" "$work/template" >"$work/drifted"
        report missing "$1" <"$work/drifted"
    else
        printf 'missing lines not counted: %s is compared with 1 tool\n' "$1"
    fi
    if [ "${2:-}" = extra ]; then
        # Two lines are the template's own: the commit that GitHub makes in a new
        # copy, and the condition that keeps the template from releasing.
        sort -u "$work/any" | comm -13 - "$work/template" |
            sed -e '/Initial commit/d' -e "/^if: github\.repository != '$owner\/$self'\$/d" \
                >"$work/drifted"
        report extra "$1" <"$work/drifted"
    fi
}

# compare_version <directive>: compare the version that go.mod gives for it.
compare_version() {
    local repo version count=0 mine newest
    mine="$(sed -n "s/^$1 //p" go.mod)"
    [ -n "$mine" ] || fail "the template's go.mod has no $1 line"
    : >"$work/versions"
    for repo in $tools; do
        version="$(sed -n "s/^$1 //p" "$work/tree/$repo/go.mod")"
        if [ -z "$version" ]; then
            printf 'left out: the go.mod of %s has no %s line\n' "$repo" "$1"
            continue
        fi
        printf '%s\n' "$version" >>"$work/versions"
        count=$((count + 1))
    done
    [ "$count" -ge 2 ] || fail "only $count tool(s) to compare the $1 line of go.mod with"
    newest="$(sort -V "$work/versions" | tail -n 1)"
    if [ "$(printf '%s\n' "$mine" "$newest" | sort -V | tail -n 1)" != "$mine" ]; then
        report behind go.mod <<<"$1 $mine, and the newest in use is $newest"
    fi
}

compare .github/workflows/build.yml extra
compare .github/workflows/govulncheck.yml extra
compare .golangci.yml extra
compare glyph.toml extra
compare LICENSE extra
compare .editorconfig extra
compare .gitignore
compare scripts/check.sh
compare flake.nix
compare_version go
compare_version toolchain

# The tools whose release is built on glyph's draft, as the template's is.
drafted=''
for repo in $tools; do
    [ ! -f "$work/tree/$repo/.github/workflows/update-tap.yml" ] || drafted="$drafted $repo"
done
printf 'compared the release with:%s\n' "${drafted:- no tool}"
tools="$drafted"
least=1
compare .github/workflows/release.yml extra
compare .github/workflows/update-tap.yml extra

[ "$drift" = 0 ] || cat <<END
missing: every tool has the line, and the template does not. extra: the template has it, and no tool does.
behind: raise go by hand. This raises toolchain to the newest patch of its minor:
  gh workflow run go-toolchain-bump.yml -R $owner/.github -f dry-run=false -f only-repo=$self
END
printf 'drift: %s\n' "$drift"
[ "$drift" = 0 ]
