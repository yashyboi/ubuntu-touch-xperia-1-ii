#!/usr/bin/env python3
"""Userspace sink for the msm DP debugfs simulator (sim mode).
Fakes a DP monitor on the USB-C port so the external-display / desktop path can be
tested without hardware.  usage: dpsim.py EDID_HEX_FILE [seconds]   (root)"""
import os, sys, time
D = "/sys/kernel/debug/drm_dp/"
def w(node, s):
    with open(D + node, "w") as f: f.write(s)
mirror = bytearray(4096)
def setdpcd(addr, data):
    mirror[addr:addr + len(data)] = bytes(data)
    w("dpcd", "%04x" % addr + bytes(data).hex())
edid = open(sys.argv[1]).read().strip()
dur = float(sys.argv[2]) if len(sys.argv) > 2 else 600
w("sim", "1")
w("edid", edid)
# sink status: 1 sink, lanes 0-3 CR/EQ/symbol-lock done, interlane aligned
setdpcd(0x200, [0x01, 0x00, 0x77, 0x77, 0x01, 0x00, 0x00, 0x00])
setdpcd(0x600, [0x01])
# receiver caps: DPCD 1.2, HBR (2.7G), 2 lanes + enhanced framing, downspread
setdpcd(0x000, [0x12, 0x0A, 0x82, 0x01, 0x00, 0x00, 0x01, 0x00,
                0x02, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00])
print("sim ready; responder running", flush=True)
end = time.time() + dur
reads = writes = 0
connected = False
while time.time() < end:
    s = open(D + "dpcd").read().strip()
    parts = [p for p in s.split("0x") if p]
    if not parts:
        time.sleep(0.001); continue
    reg = int(parts[0], 16)
    if reg == 0xFFFF:
        if not connected:
            w("hpd", "1"); connected = True; print("hpd connect", flush=True)
        time.sleep(0.001); continue
    if len(parts) > 1:              # source wrote; reading the node completed it
        for i, v in enumerate(parts[1:]):
            mirror[reg + i] = int(v, 16)
        # keep training status "done" whatever pattern the source sets
        writes += 1
    else:                           # source reads reg; complete with current byte
        w("dpcd", "%04x%02x" % (reg, mirror[reg]))
        reads += 1
    if (reads + writes) % 50 == 1:
        print("aux reads=%d writes=%d last=0x%x" % (reads, writes, reg), flush=True)
print("timeout: disconnecting", flush=True)
w("hpd", "0"); time.sleep(1); w("sim", "0")
