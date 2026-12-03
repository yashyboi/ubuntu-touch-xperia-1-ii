#!/usr/bin/env python3
"""Drive a biometryd fingerprint enrollment over D-Bus (same path as System Settings).

Usage (on the phone, as the desktop user):  python3 fp-enroll-test.py [timeout_s] [identify]
"""
import sys, os
import dbus, dbus.service, dbus.mainloop.glib
from gi.repository import GLib

APP = "lomiri-system-settings"
TIMEOUT = int(sys.argv[1]) if len(sys.argv) > 1 else 30
MODE = sys.argv[2] if len(sys.argv) > 2 else "enroll"

dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
bus = dbus.SystemBus()
loop = GLib.MainLoop()
result = {"rc": 2}

class Observer(dbus.service.Object):
    IFACE = "com.ubports.biometryd.Operation.Observer"
    @dbus.service.method(IFACE, in_signature="", out_signature="")
    def OnStarted(self): print("OnStarted", flush=True)
    @dbus.service.method(IFACE, in_signature="da{sv}", out_signature="")
    def OnProgress(self, p, d): print("OnProgress %.2f %s" % (p, dict(d)), flush=True)
    @dbus.service.method(IFACE, in_signature="", out_signature="")
    def OnCancelled(self): print("OnCancelled", flush=True); loop.quit()
    @dbus.service.method(IFACE, in_signature="s", out_signature="")
    def OnFailed(self, r): print("OnFailed", r, flush=True); loop.quit()
    @dbus.service.method(IFACE, in_signature="v", out_signature="")
    def OnSucceeded(self, v): print("OnSucceeded", v, flush=True); result["rc"] = 0; loop.quit()

svc = bus.get_object("com.ubports.biometryd.Service", "/", introspect=False)
dev_path = dbus.Interface(svc, "com.ubports.biometryd.Service").DefaultDevice()
dev = bus.get_object("com.ubports.biometryd.Service", dev_path, introspect=False)
devi = dbus.Interface(dev, "com.ubports.biometryd.Device")
if MODE == "identify":
    idp = devi.Identifier()
    op_path = dbus.Interface(bus.get_object("com.ubports.biometryd.Service", idp, introspect=False),
                             "com.ubports.biometryd.Identifier").IdentifyUser(APP)
else:
    tsp = devi.TemplateStore()
    ts = dbus.Interface(bus.get_object("com.ubports.biometryd.Service", tsp, introspect=False), "com.ubports.biometryd.TemplateStore")
    op_path = ts.Enroll(APP, dbus.Int32(os.getuid()))
print("operation:", op_path, flush=True)
obs = Observer(bus, "/pdx203/observer")
op = dbus.Interface(bus.get_object("com.ubports.biometryd.Service", op_path, introspect=False), "com.ubports.biometryd.Operation")
op.StartWithOberserver(dbus.ObjectPath("/pdx203/observer"))
def timeout():
    print("timeout; cancelling", flush=True)
    try: op.Cancel()
    except Exception as e: print(e)
    loop.quit()
GLib.timeout_add_seconds(TIMEOUT, timeout)
loop.run()
sys.exit(result["rc"])
