#!/usr/bin/env bash
# Usage: promote.sh <from-env> <to-env>
# Copies the image tag from one env values file to the next, on a new branch. You open the PR.
set -euo pipefail
cd "$(dirname "$0")/.."
FROM=$1; TO=$2
TAG=$(grep -oP 'tag: "\K[^"]+' envs/$FROM.yaml)
echo "Promoting tag $TAG from $FROM to $TO"
sed -i "s/tag: \"[^\"]*\"/tag: \"$TAG\"/" envs/$TO.yaml
git diff --stat
git add envs/$TO.yaml
git commit -m "promote: $TO -> image tag $TAG (from $FROM)"
git push -u origin HEAD
