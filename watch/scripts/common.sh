# Shared by deploy.sh and uninstall.sh. Sourced, not run.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

env_file="$here/local.env"
if [[ ! -f "$env_file" ]]; then
  echo "missing $env_file -- copy local.env.example to local.env and fill it in" >&2
  exit 1
fi
# shellcheck source=/dev/null
source "$env_file"
: "${BUNDLE_ID_PREFIX:?set BUNDLE_ID_PREFIX in local.env}"

export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
build="$here/build"
phone_id="$BUNDLE_ID_PREFIX.RelicHR"
watch_id="$BUNDLE_ID_PREFIX.RelicHR.watchkitapp"

# UDID of the first physical device of a type ("iPhone" or "appleWatch"),
# unless PHONE_DEVICE / WATCH_DEVICE in local.env names one.
find_device() {
  local json
  json="$(mktemp)"
  xcrun devicectl list devices --json-output "$json" --omit-deprecated-fields-in-json >/dev/null 2>&1
  python3 -I - "$json" "$1" <<'PY'
import json, sys
for d in json.load(open(sys.argv[1]))["result"]["devices"]:
    hw = d["properties"]["hardware"]
    if hw.get("reality") == "physical" and hw.get("deviceType") == sys.argv[2]:
        print(hw["udid"])
        break
PY
  rm -f "$json"
}
