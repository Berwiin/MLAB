#!/bin/bash
# Ulozi out/ do samostatne vetve check-<system> (prepise predchozi vysledky).
[ -d out ] || exit 0
REPO="https://x-access-token:$2@github.com/$GITHUB_REPOSITORY.git"
T=$(mktemp -d); cp -r out/. "$T"; cd "$T"
find . -size +20M -delete
git init -q; git checkout -q -b "check-$1"
git config user.name mlab-check; git config user.email mlab-check@users.noreply.github.com
git add -A; git commit -qm "Vysledky kontroly $1"
git push -qf "$REPO" "check-$1"
