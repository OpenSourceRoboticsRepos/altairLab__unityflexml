#!/bin/bash
# Run the prebuilt UnityFlexML Windows player (dvrk-xr.exe: FleX D3D11 soft-tissue scene,
# dVRK PSM driven by the shipped ML-Agents policy "behaviour 4" via Barracuda inference)
# under Wine + DXVK inside Xvfb for DEMO_SECONDS, take screenshots every SHOT_EVERY s,
# then evaluate the Unity player log and the screenshots.
set -u
OUT=${OUT:-/out}; mkdir -p "$OUT"; rm -f "$OUT"/screen_*.png
LOG="$OUT/player.log"; rm -f "$LOG"
SHOT_EVERY=${SHOT_EVERY:-10}
echo "[demo] player dir: $PLAYER_DIR, duration: ${DEMO_SECONDS}s"
vulkaninfo --summary 2>/dev/null | grep -E "deviceName" | head -1
Xvfb :99 -screen 0 1280x720x24 >/dev/null 2>&1 &
export DISPLAY=:99; sleep 2
cd "$PLAYER_DIR"
# Wine virtual desktop: DXVK's dxgi divides by the refresh rate, which is 0 on a bare Xvfb
timeout -s KILL "$DEMO_SECONDS" wine explorer /desktop=unity,1024x576 dvrk-xr.exe \
    -logFile 'Z:\out\player.log' -screen-fullscreen 0 -screen-width 1024 -screen-height 576 \
    -force-d3d11 > "$OUT/wine.log" 2>&1 &
PID=$!
sleep 3; import -window root -crop 1024x576+128+72 "$OUT/screen_003s.png" 2>/dev/null
t=0
while kill -0 $PID 2>/dev/null; do
  sleep "$SHOT_EVERY"; t=$((t+SHOT_EVERY))
  [ "$t" -lt "$DEMO_SECONDS" ] || break
  import -window root -crop 1024x576+128+72 "$OUT/screen_$(printf %03d $t)s.png" 2>/dev/null
done
wait $PID 2>/dev/null
wineserver -k 2>/dev/null
[ -f "$LOG" ] && sed -i 's/\r$//' "$LOG"   # Unity writes CRLF
cnt() { local n; n=$(grep -cE "$1" "$LOG" 2>/dev/null); echo "${n:-0}"; }
echo "[demo] ---- player log ----"
grep -E "Renderer:|Version: +Direct3D|Initialize engine|Crash!!!|Exception" "$LOG" | sort -u | head
CRASH=$(cnt "Crash!!!|DllNotFound|EntryPointNotFound")
FLEX=$(cnt "^GraspFat active")
GRASP=$(cnt "^GraspFat active.*: True")
EPIS=$(grep -E "^relgrasp" "$LOG" | awk '$NF=="True" && p!="True"{n++} {p=$NF} END{print n+0}')
DONE=$(cnt "^I am done")
echo "[demo] FleX actor updates: $FLEX; updates with fat grasped: $GRASP; episode resets (max-step): $EPIS; success events ('I am done'): $DONE; crashes: $CRASH"
echo "[demo] ---- tumour (green) pixel fraction per screenshot ----"
MAXG=0
for f in "$OUT"/screen_*.png; do
  [ -f "$f" ] || continue
  g=$(convert "$f" -fuzz 30% -fill black +opaque "rgb(50,220,50)" -fill white -opaque "rgb(50,220,50)" \
        -colorspace gray -format "%[fx:mean*100]" info:)
  printf "[demo] %s tumour visible: %.2f%% of frame\n" "$(basename $f)" "$g"
  MAXG=$(awk -v a="$MAXG" -v b="$g" 'BEGIN{print (b>a)?b:a}')
done
OK=$(awk -v c="$CRASH" -v f="$FLEX" -v g="$GRASP" -v e="$EPIS" -v m="$MAXG" 'BEGIN{print (c==0 && f>0 && g>0 && e>0 && m>0.5)?1:0}')
if [ "$OK" = 1 ]; then echo "[demo] RESULT: PASS (FleX scene ran, policy grasped and retracted fat, tumour exposed up to ${MAXG}% of frame)"
else echo "[demo] RESULT: FAIL"; fi
