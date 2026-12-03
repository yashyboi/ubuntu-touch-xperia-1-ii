#!/bin/sh
# Fake a DP monitor on the USB-C port (msm drm_dp debugfs sim) to test desktop mode
# without hardware. Copy dpsim.py, dpsim-edid.hex and this script to the same dir on
# the phone, then as root:  dpsim-ctl.sh start [secs] | stop
# Sim bypasses USB-C alt-mode negotiation; a real monitor test is still needed.
DIR=$(cd "$(dirname "$0")" && pwd)
D=/sys/kernel/debug/drm_dp
stop() { for p in $(pgrep -f "python3 $DIR/dpsim.py"); do kill $p; done; sleep 1
         echo 0 > $D/hpd 2>/dev/null; sleep 1; echo 0 > $D/sim 2>/dev/null; sleep 1; }
case "$1" in
  stop) stop; echo stopped ;;
  start) stop; nohup python3 "$DIR/dpsim.py" "$DIR/dpsim-edid.hex" ${2:-900} > /run/dpsim.log 2>&1 < /dev/null &
         sleep 6; cat /run/dpsim.log; cat /sys/class/drm/card0-DP-1/status ;;
  *) echo "usage: $0 start [secs] | stop"; exit 1 ;;
esac
