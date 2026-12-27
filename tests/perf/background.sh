#!/bin/sh
# Memory of apps in the background (AC241). Opens a fixed list, goes home, waits, prints PSS and private dirty per app in kB, then the time to come back.
# usage: tests/perf/background.sh SERIAL TAG    -> results/bg-TAG.txt    Wait until no dex2oat runs after a flash.
S=$1; O=$(dirname "$0")/results/bg-$2.txt; A="com.android.settings/.Settings com.android.contacts/.activities.PeopleActivity com.android.gallery3d/.app.Gallery com.android.calendar/.AllInOneActivity com.aurora.store/.ComposeActivity org.fdroid.fdroid/org.fdroid.MainActivity"
a() { adb -s "$S" shell "$@" | tr -d '\r'; }
: > "$O"
for r in 1 2 3; do
  for c in $A; do a "am force-stop ${c%%/*}" >/dev/null; done; sleep 3
  for c in $A; do a "am start -W -n $c" >/dev/null; sleep 7; a input keyevent 3; sleep 1; done; sleep 40
  for c in $A; do p=${c%%/*}; m=$(a "dumpsys meminfo $p" | awk '$1=="TOTAL"{print $2, $4+0; exit}'); echo "round $r $p pss_dirty ${m:-gone}" >> "$O"; done
  echo "round $r available $(a cat /proc/meminfo | awk '/^MemFree|^Cached/{s+=$2} END{print s}')" >> "$O"
  for c in $A; do echo "round $r ${c%%/*} back_ms $(a "am start -W -n $c" | awk -F: '/ThisTime/{print $2}')" >> "$O"; sleep 2; a input keyevent 3; sleep 1; done
done
awk '{k=$3" "$4; v=$5+0; n[k]++; s[k]+=v; if(NF>5){k2=k" dirty"; n[k2]++; s[k2]+=$6}} END{for(k in n) printf "%s mean %.0f\n", k, s[k]/n[k]}' "$O" | sort
