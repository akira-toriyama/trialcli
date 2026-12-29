#!/bin/bash
# Turn a fresh copy of this template into a new tool, in place: put the tool's
# name and description where the placeholders are, and delete what only the
# template needs, this script included. The changes are left staged, not
# committed.
#
#   ./template/init.sh [--ignore-template-status] <name> "<description>"
#
#   <name>         the name of the command, the module and the repository, such as
#                  quern.
#   <description>  one line without a full stop at the end: the help and the flake
#                  use it too, and the help adds one.
#
# It first reads the newest finished run of the template's own check on main, and
# changes nothing unless that run succeeded in the last 14 days: a weekly run can
# be missed once, and a schedule that has stopped is noticed.
# --ignore-template-status prints what it read and goes on.
#
# Exits 2 on a wrong argument, and 1 when it stops for any other reason.

set -euo pipefail
# In other locales, [a-z] can match upper case as well.
export LC_ALL=C

template=akira-toriyama/go-template
placeholder='A command-line tool that does nothing yet'
max_age=14

usage='usage: ./template/init.sh [--ignore-template-status] <name> "<description>"'

fail() {
    printf 'init.sh: %s\n' "$1" >&2
    exit "${2:-1}"
}

# Print the state of the template's check, and return 1 unless a new tool may
# start from it.
template_status() {
    local run conclusion age url
    # A pull request from a fork's main counts as a run on main, and has only two
    # of the four jobs.
    if ! run="$(gh run list -R "$template" --workflow template.yml --branch main \
        --status completed --limit 20 --json conclusion,createdAt,event,url --jq '
            map(select(.event != "pull_request"))[0] // empty
            | [.conclusion, ((now - (.createdAt | fromdate)) / 86400 | floor), .url]
            | join(" ")')"; then
        printf 'template check: cannot be read\n'
        return 1
    fi
    if [ -z "$run" ]; then
        printf 'template check: no finished run on main\n'
        return 1
    fi
    read -r conclusion age url <<<"$run"
    printf 'template check: %s, %s day(s) ago, %s\n' "$conclusion" "$age" "$url"
    [ "$conclusion" = success ] && [ "$age" -le "$max_age" ]
}

main() {
    local ignore=0
    case "${1:-}" in
        -h | --help) printf '%s\n' "$usage"; exit 0 ;;
        --ignore-template-status) ignore=1; shift ;;
    esac
    [ $# -eq 2 ] || fail "$usage" 2
    local name="$1" description="$2"

    [[ "$name" =~ ^[a-z][a-z0-9-]*$ ]] ||
        fail "the name \"$name\" must be a lower-case letter followed by lower-case letters, digits and hyphens, such as quern" 2
    # The check at the end would take these for the template's own name and folder.
    case "$name" in
        *go-template* | *gotemplate* | *template)
            fail "the name \"$name\" cannot be told from the template's own: choose another" 2 ;;
    esac
    # It is pasted into a format string of Go in backquotes, and into strings of
    # Nix.
    case "$description" in
        '') fail "the description is empty: $usage" 2 ;;
        *[\"\\\`\$%]* | *$'\n'*) fail 'the description must be one line without ", \, `, $ or %' 2 ;;
    esac

    cd "$(dirname "${BASH_SOURCE[0]}")/.."
    [ -z "$(git status --porcelain)" ] ||
        fail 'there are uncommitted changes: commit or stash them first ("git status" lists them)'

    if ! template_status && [ "$ignore" = 0 ]; then
        cat >&2 <<END
init.sh: nothing was changed. Repair $template first, or run its check again:
  gh workflow run template.yml -R $template
To start from it as it is, pass --ignore-template-status.
END
        exit 1
    fi

    git mv -f template/cli/README.md template/cli/CLAUDE.md .
    # Not among the template's own workflows: fleet-sync gives the key for writing
    # to the Homebrew tap to each repository that has this file there.
    git mv template/cli/update-tap.yml .github/workflows/
    git rm -r --quiet template .github/workflows/template.yml
    rm -rf template

    local path
    # A condition that keeps a job from running in the template goes, with its
    # comment. First, because it holds the placeholder: with the new name in it,
    # the job would never run in the new repository.
    { git grep -l "^ *if: .*$template" -- .github/workflows || true; } | while IFS= read -r path; do
        perl -0pi -e 's/(?:^ *#.*\n)*^ *if: .*go-template.*\n//mg' "$path"
    done

    git ls-files | grep go-template | while IFS= read -r path; do
        mkdir -p "$(dirname "${path//go-template/$name}")"
        git mv "$path" "${path//go-template/$name}"
    done
    # shellcheck disable=SC2016 # the variables are perl's
    git grep -lzI -e go-template -e "$placeholder" |
        name="$name" old="$placeholder" new="$description" \
            xargs -0 perl -pi -e 's/\Q$ENV{old}\E/$ENV{new}/g; s/go-template/$ENV{name}/g'

    # Added first: git grep does not see a renamed file that is not in the index.
    git add -A
    local left
    left="$(
        git ls-files | grep -i -e 'go-\{0,1\}template' -e template/ || true
        git grep -n -i -e 'go-\{0,1\}template' -e template/ || true
    )"
    [ -z "$left" ] || fail "these still name the template or its folder. Repair $template first; \"git reset --hard\" undoes this run:
$left"

    cat <<END
$name is ready, and its changes are staged. Next:
  sh scripts/check.sh
  git commit -m ':tada:(cli)= start $name from the template'
  git push
The steps after that: https://github.com/$template#make-a-new-tool
END
}

# bash reads a script as it runs it, and this one deletes itself: main is read
# whole before it starts, and nothing follows it.
main "$@"
