#!/usr/bin/env bash
# Drill 3: new image tag merged to dev values only. Staging and prod must stay on the old tag.
set -euo pipefail
cd "$(dirname "$0")"
source ./lib.sh
dg_guard
NEW=1.1.0
docker tag dg-app:2767a9e dg-app:$NEW
kind load docker-image dg-app:$NEW --name dg-cluster
now() { date +%s.%N; }
sed -i "s/tag: \"[^\"]*\"/tag: \"$NEW\"/" ../envs/dev.yaml
git add ../envs/dev.yaml
git commit -qm "drill 3: bump dev image tag to $NEW"
git push -q origin main
t0=$(now)
for i in $(seq 1 150); do
  v=$(curl -s localhost:23081/version || true)
  echo "$v" | grep -q "\"$NEW\"" && break
  sleep 1
done
t1=$(now)
el=$(echo "$t1 - $t0" | bc -l)
printf "RESULT drill=3 dev_updated_seconds_after_push=%.1f\n" "$el"
for p in 23081 23082 23083; do curl -s localhost:$p/version; echo; done
