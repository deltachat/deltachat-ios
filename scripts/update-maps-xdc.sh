#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
assets_dir="$script_dir/../deltachat-ios/Assets"
run_id=$(gh run list --repo deltachat/maps --workflow create-xdc.yml \
  --branch main --status success --limit 1 --json databaseId \
  --jq '.[0].databaseId // empty')

if [[ -z "$run_id" ]]; then
  echo "No successful maps workflow run found on main" >&2
  exit 1
fi

tmpdir=$(mktemp -d "$assets_dir/.maps-update.XXXXXX")
trap 'rm -f "$tmpdir/maps.xdc"; rmdir "$tmpdir"' EXIT

gh run download "$run_id" --repo deltachat/maps --name maps-xdc --dir "$tmpdir"
if [[ ! -f "$tmpdir/maps.xdc" ]]; then
  echo "Artifact does not contain maps.xdc" >&2
  exit 1
fi
mv -f "$tmpdir/maps.xdc" "$assets_dir/maps.xdc"

echo "Downloaded latest maps.xdc from deltachat/maps to $assets_dir"
echo ""
echo "Increment mapsVersion in MapViewController.swift for changes to take effect for users who already used the maps app"
