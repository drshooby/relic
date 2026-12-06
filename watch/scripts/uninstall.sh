#!/usr/bin/env bash
# The reverse of deploy.sh: remove Relic HR from the paired Apple Watch and the
# iPhone, and delete the local build output. Safe to re-run; anything already
# gone is skipped. Redeploying later is just scripts/deploy.sh again.
#
# It can't turn Developer Mode off -- only the device can. See ../README.md,
# "Putting it away".
set -euo pipefail

# shellcheck source=common.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

remove() { # device udid, bundle id, label
  if xcrun devicectl device uninstall app --device "$1" "$2" >/dev/null 2>&1; then
    echo "    removed $2 from the $3"
  else
    echo "    $2 not on the $3 (or the $3 isn't reachable) -- skipped"
  fi
}

# Watch first: removing the iPhone app can leave its companion watch app
# orphaned on the watch rather than removing it.
watch="${WATCH_DEVICE:-$(find_device appleWatch)}"
if [[ -n "$watch" ]]; then
  echo "==> Apple Watch"
  remove "$watch" "$watch_id" "Apple Watch"
else
  echo "==> no Apple Watch found -- skipped (is the Mac firewall's stealth mode on?)"
fi

phone="${PHONE_DEVICE:-$(find_device iPhone)}"
if [[ -n "$phone" ]]; then
  echo "==> iPhone"
  remove "$phone" "$phone_id" "iPhone"
else
  echo "==> no iPhone found -- skipped"
fi

rm -rf "$build"
echo "==> deleted $build"
