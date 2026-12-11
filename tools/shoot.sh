#!/bin/bash
# Usage: tools/shoot.sh <plan> [preset] [WxH]   -> /opt/build/shots/<plan>_*.png, log /opt/build/<plan>.log
cd "$(dirname "$0")/.." || exit 1
ulimit -v 12000000
timeout ${TIMEOUT:-3500} xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . ${RENDERER:+--rendering-method gl_compatibility --rendering-driver opengl3} --resolution ${3:-960x540} -- --shot /opt/build/shots/$1 --plan $1 --preset ${2:-0} --maxsec ${MAXSEC:-3000} ${LOWCOST:+--lowcost} > /opt/build/$1.log 2>&1
grep -E "SHOT|SCRIPT ERROR|SELFTEST|^ERROR" /opt/build/$1.log | grep -v -E "ALSA|status < 0"
