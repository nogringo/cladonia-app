#!/bin/sh
# Takes the Zapstore screenshot of the notification shade, posted by
# tool/notifications_demo.dart. It replaces the app on the device, so it asks
# for the serial of an emulator kept for screenshots.
set -eu
cd "$(dirname "$0")/.."

: "${ANDROID_SERIAL:?set ANDROID_SERIAL to the screenshot emulator, as adb devices lists it}"
export ANDROID_SERIAL
app=net.cladonia.app
demo() { adb shell am broadcast -a com.android.systemui.demo -e command "$@" >/dev/null; }

# Taps the nth Expand button of the shade.
expand() {
  # The dump fails while the shade still moves.
  for _ in $(seq 10); do
    adb shell uiautomator dump /sdcard/ui.xml | grep -q 'dumped to' && break
    sleep 1
  done
  bounds=$(adb shell cat /sdcard/ui.xml | tr '>' '\n' |
    grep 'resource-id="android:id/expand_button"' |
    sed -n "$1s/.*bounds=\"\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]\".*/\1 \2 \3 \4/p")
  [ -n "$bounds" ] || { echo "No Expand button number $1 in the shade" >&2; exit 1; }
  read -r left top right bottom <<EOF
$bounds
EOF
  adb shell input tap $(((left + right) / 2)) $(((top + bottom) / 2))
  sleep 2
}

flutter build apk --debug -t tool/notifications_demo.dart
adb install -r build/app/outputs/flutter-apk/app-debug.apk
adb shell pm grant "$app" android.permission.POST_NOTIFICATIONS
adb shell settings put global heads_up_notifications_enabled 0

adb shell settings put global sysui_demo_allowed 1
demo enter
demo clock -e hhmm 1000
demo battery -e level 100 -e plugged false
demo network -e wifi show -e level 4 -e fully true
demo network -e mobile hide

adb shell input keyevent KEYCODE_WAKEUP
adb shell wm dismiss-keyguard
adb shell am force-stop "$app"
adb logcat -c
adb shell am start -W -n "$app/.MainActivity" >/dev/null
for _ in $(seq 30); do
  adb logcat -d | grep -q 'Demo notifications posted' && break
  sleep 1
done
adb shell input keyevent KEYCODE_HOME

# Other apps' notifications stay out of the picture.
adb shell dumpsys notification |
  sed -n 's/.*NotificationRecord(.* key=\([^:]*\): .*/\1/p' | sort -u |
  grep -v "|$app|" |
  while read -r key; do
    adb shell "cmd notification snooze --for 600000 '$key'" </dev/null >/dev/null
  done

adb shell cmd statusbar expand-notifications
sleep 2
expand 1 # the newest account's group
expand 2 # its thread, with a line per event
adb exec-out screencap -p > docs/screenshots/notifications.png

adb shell cmd statusbar collapse
demo exit
adb shell settings put global heads_up_notifications_enabled 1
echo "Saved docs/screenshots/notifications.png"
