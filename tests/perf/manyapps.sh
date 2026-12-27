#!/bin/sh
# Many apps at once: start times on every return, free memory, what was killed and why. usage: ANDROID_SERIAL=... tests/perf/manyapps.sh [ROUNDS]
L="com.android.settings/.Settings com.android.contacts/.activities.PeopleActivity com.android.gallery3d/.app.Gallery com.android.calendar/.AllInOneActivity com.aurora.store/.ComposeActivity org.fdroid.fdroid/org.fdroid.MainActivity com.android.calculator2/.Calculator com.android.deskclock/.DeskClock com.android.browser/.BrowserActivity com.android.mms/.ui.ConversationList com.android.documentsui/.DocumentsActivity com.android.music/.MusicBrowserActivity"
adb logcat -c; adb logcat -b events -c; r=0
while [ $r -lt ${1:-3} ]; do r=$((r+1)); echo "round $r"
  for c in $L; do t=$(adb shell am start -W -n $c | awk -F: '/ThisTime/{print $2}' | tr -d '\r '); printf "%s=%s " "$(echo ${c%%/*} | sed 's/.*\.//')" "$t"; sleep 4; done; echo; adb shell input keyevent 3; sleep 3
  adb shell cat /proc/meminfo | awk '/^MemFree|^Cached|^SwapFree/{printf "%s %d MB  ",$1,$2/1000} END{print ""}'; done
echo "killed by the activity manager:"; adb logcat -d -b events | grep -a 'am_kill\|am_anr\|am_crash' | awk -F'[][]' '{print $2}' | cut -d, -f3,5 | sort | uniq -c
echo "died: $(adb logcat -d -b events | grep -a -c am_proc_died), low memory events: $(adb logcat -d -b events | grep -a -c am_low_memory), crashes: $(adb logcat -d | grep -v TEL_AT | grep -a -c 'FATAL EXC\|Fatal signal')"
