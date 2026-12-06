#!/usr/bin/env bash
# Build Relic HR and put it on the iPhone and the paired Apple Watch without
# Xcode's Run button, which can stall forever copying OS symbols off the watch
# (see ../README.md). Re-run it weekly: free-account profiles expire in 7 days.
#
#   scripts/deploy.sh          build, install and launch both apps
#   scripts/deploy.sh phone    iPhone app only
#   scripts/deploy.sh watch    watch app only
set -euo pipefail

what="${1:-all}"
case "$what" in
  all | phone | watch) ;;
  *) echo "usage: $0 [all|phone|watch]" >&2; exit 2 ;;
esac

# shellcheck source=common.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
: "${DEVELOPMENT_TEAM:?set DEVELOPMENT_TEAM in local.env}"
phone_app="$build/Debug-iphoneos/RelicHR.app"
watch_app="$build/Debug-watchos/RelicHR Watch App.app"

# Build one scheme for one specific device. Naming the device is what makes
# -allowProvisioningDeviceRegistration register it with your team: a free
# account can't add devices on the web, and a profile only installs on the
# devices it lists ("This provisioning profile cannot be installed on this
# device" otherwise). -allowProvisioningUpdates creates and renews the 7-day
# profiles with the account signed in to Xcode.
build_for() { # scheme, device udid
  xcodebuild -quiet \
    -project "$here/RelicHR.xcodeproj" -scheme "$1" -configuration Debug \
    -destination "id=$2" \
    -allowProvisioningUpdates -allowProvisioningDeviceRegistration \
    DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM" BUNDLE_ID_PREFIX="$BUNDLE_ID_PREFIX" \
    SYMROOT="$build" OBJROOT="$build/obj" \
    build
}

install_and_launch() { # device udid, app path, bundle id, label
  echo "==> installing on $4"
  xcrun devicectl device install app --device "$1" "$2" --timeout 300 >/dev/null
  if xcrun devicectl device process launch --device "$1" --terminate-existing "$3" >/dev/null 2>&1; then
    echo "    launched $3"
  else
    # Almost always the first install from a new free account: the device
    # refuses to run it until you trust the developer profile, once.
    echo "    installed, but the $4 refused to launch it. First time? On the $4:" >&2
    echo "    Settings > General > VPN & Device Management > your developer account > Trust" >&2
  fi
}

if [[ "$what" != watch ]]; then
  phone="${PHONE_DEVICE:-$(find_device iPhone)}"
  [[ -n "$phone" ]] || { echo "no iPhone found -- plug it in, unlock it, and Trust this Mac" >&2; exit 1; }
  echo "==> building for iPhone"
  build_for RelicHR "$phone"
  install_and_launch "$phone" "$phone_app" "$phone_id" "iPhone"
fi

if [[ "$what" != phone ]]; then
  watch="${WATCH_DEVICE:-$(find_device appleWatch)}"
  [[ -n "$watch" ]] || { echo "no Apple Watch found -- is the Mac firewall's stealth mode on? (README: setup)" >&2; exit 1; }
  echo "==> building for Apple Watch"
  build_for "RelicHR Watch App" "$watch"
  install_and_launch "$watch" "$watch_app" "$watch_id" "Apple Watch"
fi
