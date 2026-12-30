#!/bin/bash
# Protects the Mac's soldered SSD from swapping (owner's wish, 2026-12-30). Every 20 s: free memory, swap in use, pages swapped out.
#   scripts/ram-watch.sh [MAX_SWAP_MB=10240] [MIN_FREE_PERCENT=3]     log: artifacts/logs/ram-watch.log
# Over a limit twice in a row: stops our local model (scripts/local-llm.sh stop), says why, and ends with 1. Stops nothing else.
R=$(cd "$(dirname "$0")/.." && pwd); L=$R/artifacts/logs/ram-watch.log; S=${1:-10240}; F=${2:-3}; bad=0
while :; do
  swap=$(sysctl -n vm.swapusage | sed -E 's/.*used = ([0-9]+).*/\1/'); free=$(memory_pressure -Q | sed -nE 's/.*percentage: ([0-9]+)%.*/\1/p')
  out=$(vm_stat | awk '/Swapouts/{gsub(/\./,"",$2); print $2}')
  [ -n "$swap" ] && [ -n "$free" ] && [ -n "$out" ] || { echo "ram-watch: cannot read the memory state"; exit 2; }
  echo "$(date '+%F %T') free=$free% swap=${swap}MB swapouts=$out" >> "$L"
  if [ "$swap" -gt "$S" ] || [ "$free" -lt "$F" ]; then bad=$((bad+1)); else bad=0; fi
  if [ $bad -ge 2 ]; then
    echo "RAM LOW: free $free%, swap $swap MB. $("$R/scripts/local-llm.sh" stop)"; ps -axo rss,comm | sort -rn | head -5 | awk '{printf "%d MB %s\n",$1/1024,$2}'; exit 1
  fi
  sleep 20
done
