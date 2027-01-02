#!/usr/bin/env zsh
# App Store screenshots: runs the screenshot UI tests per device and language, exports the PNGs.
#   scripts/screenshots.sh                          # every device, en + fr
#   DEVICES="iPhone 17 Pro Max" LANGS=en scripts/screenshots.sh
#   WATCH_DEVICES="" scripts/screenshots.sh         # phone and iPad only
#   DARK=1 scripts/screenshots.sh                   # dark appearance (iPhone/iPad)
#   LARGE=1 scripts/screenshots.sh                  # the largest text size, to check layouts (iPhone/iPad)
#   SHOWCASE_SERVER=https://host SHOWCASE_USER=u SHOWCASE_PASSWORD=p scripts/screenshots.sh
#                                                   # shelf from the account's AudiobookShelf collections
# Output: Screenshots/<lang>/<device>/<name>.png
set -euo pipefail
cd "$(dirname "$0")/.."

# The iPhone Duo shoots whatever pose Device Hub left it in: half-open it first for the fold layouts.
DEVICES=${DEVICES-"iPhone 18 Pro Max|iPad Pro 13-inch (M5)|iPhone Duo"}
WATCH_DEVICES=${WATCH_DEVICES-"Apple Watch Series 11 (46mm)|Apple Watch Ultra 4 (49mm)"}
LANGS=${LANGS:-"en fr"}
DARK=${DARK:-0}
LARGE=${LARGE:-0}
OUT=Screenshots
WORK=$(mktemp -d)

# shoot <device> <scheme> <test> <bundle id> : one xcodebuild run per language, PNGs into $OUT.
shoot() {
  local device=$1 scheme=$2 test=$3 bundle=$4
  # Newest runtime wins: an older-OS twin of the same name cannot run an iOS 26 app.
  local udid
  udid=$(xcrun simctl list devices available -j | jq -r --arg n "$device" '.devices | to_entries | sort_by(.key) | reverse | .[].value[] | select(.name==$n) | .udid' | head -1)
  [[ -n "$udid" ]] || { echo "no simulator named '$device'"; exit 1; }
  xcrun simctl boot "$udid" 2>/dev/null || true
  # A store left by an older build can fail to migrate; the app then runs on a fallback store and
  # the screenshots lie. Start from nothing.
  xcrun simctl uninstall "$udid" "$bundle" 2>/dev/null || true
  # Watch simulators have no status bar to override.
  xcrun simctl status_bar "$udid" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 2>/dev/null || true

  # The simulator's own setting: the app's sheets do not follow a size forced on its window.
  if [[ $LARGE == 1 && $scheme == Ondelia ]]; then
    local size; size=$(xcrun simctl ui "$udid" content_size)
    trap "xcrun simctl ui $udid content_size $size" EXIT
    xcrun simctl ui "$udid" content_size accessibility-extra-extra-extra-large
  fi

  for lang in ${=LANGS}; do
    local slug=${device// /-}; slug=${slug//[()]/}
    local dest="$OUT/$lang/$slug"; [[ $DARK == 1 ]] && dest="$dest-dark"
    [[ $LARGE == 1 ]] && dest="$dest-large"
    local result="$WORK/$slug-$lang.xcresult"
    echo "▶ $device · $lang"
    # TEST_RUNNER_ variables reach the test process only from the environment, not as arguments.
    TEST_RUNNER_SCREENSHOT_LANGUAGE="$lang" TEST_RUNNER_SCREENSHOT_DARK="$DARK" \
    TEST_RUNNER_SHOWCASE_SERVER="${SHOWCASE_SERVER-}" TEST_RUNNER_SHOWCASE_USER="${SHOWCASE_USER-}" \
    TEST_RUNNER_SHOWCASE_PASSWORD="${SHOWCASE_PASSWORD-}" \
    xcodebuild test -project Ondelia.xcodeproj -scheme "$scheme" \
      -destination "id=$udid" -only-testing:"$test" \
      -resultBundlePath "$result" -parallel-testing-enabled NO -quiet

    rm -rf "$dest"; mkdir -p "$dest"
    xcrun xcresulttool export attachments --path "$result" --output-path "$WORK/export" >/dev/null
    jq -r '.. | objects | select(has("exportedFileName")) | "\(.exportedFileName)\t\(.suggestedHumanReadableName)"' "$WORK/export/manifest.json" |
      while IFS=$'\t' read -r file human; do
        mv "$WORK/export/$file" "$dest/${human%%_*}.png"
        # iPad shoots landscape, but XCUIScreen saves portrait pixels with an orientation tag
        # that sips ignores. Bake the tag into the pixels (ImageMagick: brew install imagemagick).
        [[ $device == iPad* ]] && magick "$dest/${human%%_*}.png" -auto-orient -strip "$dest/${human%%_*}.png"
      done
    rm -rf "$WORK/export"
    ls "$dest"
  done
  xcrun simctl status_bar "$udid" clear 2>/dev/null || true
  if [[ -n ${size-} ]]; then xcrun simctl ui "$udid" content_size "$size"; trap - EXIT; fi
}

for device in ${(s:|:)DEVICES}; do
  shoot "$device" Ondelia OndeliaUITests/ScreenshotUITests io.jayet.Isora
done
for device in ${(s:|:)WATCH_DEVICES}; do
  shoot "$device" "OndeliaWatch Watch App" "OndeliaWatch Watch AppUITests/WatchScreenshotUITests" io.jayet.Isora.watchkitapp
done
echo "done: $OUT"
