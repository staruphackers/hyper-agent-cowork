#!/usr/bin/env bash
# Fork only: rebuild the drizzle snapshot for the fork's own migration after an
# upstream sync renumbers it. The published SQL must stay byte-identical (its
# hash marks it as applied on existing databases), so only the snapshot is new.
set -euo pipefail
cd "$(dirname "$0")/.."
migrations=packages/db/src/migrations
tag=$(node -p 'JSON.parse(require("fs").readFileSync(process.argv[1])).entries.at(-1).tag' "$migrations/meta/_journal.json")
case "$tag" in *_round_landau) ;; *) echo "last migration is $tag, not the fork migration" >&2; exit 1 ;; esac
out=$PWD/fork-snapshot
mkdir -p "$out"
cp "$migrations/meta/_journal.json" "$out/journal.committed.json"
mv "$migrations/$tag.sql" "$out/committed.sql"
if [ -f "$migrations/meta/${tag%%_*}_snapshot.json" ]; then mv "$migrations/meta/${tag%%_*}_snapshot.json" "$out/committed_snapshot.json"; fi
node -e 'const f=process.argv[1],fs=require("fs"),j=JSON.parse(fs.readFileSync(f));j.entries.pop();fs.writeFileSync(f,JSON.stringify(j,null,2))' "$migrations/meta/_journal.json"
(cd packages/db && npx tsc -p tsconfig.json && npx drizzle-kit generate --name round_landau)
cp "$migrations/$tag.sql" "$out/generated.sql"
cp "$migrations/meta/${tag%%_*}_snapshot.json" "$out/"
mv "$out/committed.sql" "$migrations/$tag.sql"
cp "$out/journal.committed.json" "$migrations/meta/_journal.json"
if diff <(sed 's/--> statement-breakpoint//;s/[[:space:]]*$//' "$migrations/$tag.sql" | grep -v '^$' | sort) <(sed 's/--> statement-breakpoint//;s/[[:space:]]*$//' "$out/generated.sql" | grep -v '^$' | sort); then
  echo "generated SQL matches the published migration"
else
  echo "::error::schema differs from the published fork migration"; exit 1
fi
