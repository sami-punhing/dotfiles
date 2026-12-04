#!/usr/bin/env bash
set -e
cd "$(dirname "$0")"
git pull --rebase --autostash
git add -A
git commit -m "${*:-update}" || true
git push
