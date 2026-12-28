#!/bin/sh
# The owner's local model (M1 Max, splash-m1) for scripts/subagent: free, offline, private logs stay on this Mac.
#   scripts/local-llm.sh start | stop | run ROLE --task "..." [scripts/subagent options] | play "goal" [minutes]
#   scripts/local-llm.sh agent DIR "task"     a read-only agent (Claude Code on the local model): it can search and read below DIR, nothing else
# EFFORT=low|medium|high|xhigh: default xhigh (the owner trusts it there), low for play.
# About 15 GB while it runs: stop it before big builds. Port 8189 (the owner's own servers use 8000 and 8001).
R=$(cd "$(dirname "$0")/.." && pwd); L=$R/artifacts/logs/local-llm.log; P=$R/artifacts/logs/local-llm.pid; C=$R/artifacts/local-llm.json
M=ISTA-DASLab/Muse-Glimmer-1.5-30B-GSQ-RCO-GGUF:IQ3_XXS
up() { curl -sf http://127.0.0.1:8189/v1/models | grep -q Muse; }
config() { printf '{"style":"openai","base_url":"http://127.0.0.1:8189/v1","model":"%s","api_key":"local","max_output_tokens":32000,"reasoning_effort":"%s","context_window":128000,"timeout":1800,"stream":true}' $M "${EFFORT:-xhigh}" > "$C"; chmod 600 "$C"; }
case $1 in
start)
  up && { echo "already running"; exit 0; }
  nohup nice splash-m1 serve --model $M --draft-model meta-models/Muse-Glimmer-1.5-30B-INT4-assistant --kv-format q4_gs32_zpf16 \
    --max-context 128K --max-memory 22G --max-concurrent-requests 2 --port 8189 --language-only --no-webui --offline > "$L" 2>&1 &
  echo $! > "$P"
  for i in $(seq 60); do up && { echo ready; exit 0; }; kill -0 "$(cat "$P")" 2>/dev/null || break; sleep 3; done
  tail -5 "$L"; exit 1;;
play)
  # play "goal" [minutes]: the model drives the phone (JBR_SERIAL, default unimalade-j7); findings in artifacts/logs/play/model-*
  [ -n "$2" ] || { echo 'usage: local-llm.sh play "goal" [minutes]'; exit 2; }
  ! pgrep -f 'corpus-run[.]py' >/dev/null || echo "note: a corpus runs in QEMU: it and the model are both slower now"
  up || "$0" start || exit 1
  EFFORT=${EFFORT:-low}; config   # a decision after every tap: speed counts
  JBR_SUBAGENT_CONFIG=$C JBR_SUBAGENT_LOCK=$R/artifacts/logs/local-llm.lock exec "$R/scripts/subagent" device --play \
    --serial "${JBR_SERIAL:-unimalade-j7}" --minutes "${3:-20}" --steps 400 --goal "$2";;
stop) [ -f "$P" ] && kill "$(cat "$P")" 2>/dev/null && rm "$P" && echo stopped;;
run)
  shift; up || { echo "start it first"; exit 1; }
  config
  JBR_SUBAGENT_CONFIG=$C JBR_SUBAGENT_LOCK=$R/artifacts/logs/local-llm.lock exec "$R/scripts/subagent" run "$@";;
agent)
  up || { echo "start it first"; exit 1; }
  cd "$2" || exit 1
  # env -i: neither the login nor the settings of the session that calls this; --restricted: file tools stay below DIR
  exec env -i HOME="$HOME" PATH="$PATH" TERM=dumb ANTHROPIC_BASE_URL=http://127.0.0.1:8189 ANTHROPIC_AUTH_TOKEN=local \
    ANTHROPIC_MODEL=$M ANTHROPIC_DEFAULT_OPUS_MODEL=$M ANTHROPIC_DEFAULT_SONNET_MODEL=$M ANTHROPIC_DEFAULT_HAIKU_MODEL=$M \
    CLAUDE_CODE_MAX_CONTEXT_TOKENS=120000 CLAUDE_CODE_AUTO_COMPACT_WINDOW=120000 CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 \
    claude -p "$3" --effort "${EFFORT:-xhigh}" --restricted --strict-mcp-config --tools "Read,Grep,Glob" --disable-slash-commands --no-session-persistence < /dev/null;;
*) sed -n 2,7p "$0"; exit 2;;
esac
