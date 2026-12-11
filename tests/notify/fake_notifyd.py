import sys
import dbus
import dbus.service
import dbus.mainloop.glib
from gi.repository import GLib

LOG = sys.argv[1]
dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)


class Notifier(dbus.service.Object):
    def __init__(self, bus):
        name = dbus.service.BusName("org.freedesktop.Notifications", bus=bus)
        super().__init__(name, "/org/freedesktop/Notifications")
        self.next_id = 1

    @dbus.service.method("org.freedesktop.Notifications", in_signature="susssasa{sv}i", out_signature="u")
    def Notify(self, app, replaces, icon, summary, body, actions, hints, timeout):
        with open(LOG, "a", encoding="utf-8") as fh:
            fh.write("%s|%s|%s|%s|%s|%d\n" % (app, icon, summary, body, sorted(hints.keys()), timeout))
        self.next_id += 1
        return self.next_id

    @dbus.service.method("org.freedesktop.Notifications", in_signature="", out_signature="as")
    def GetCapabilities(self):
        return ["body"]


    @dbus.service.method("org.freedesktop.Notifications", in_signature="", out_signature="ssss")
    def GetServerInformation(self):
        return ("fake-notifyd", "archive-test", "0.1", "1.2")


bus = dbus.SessionBus()
Notifier(bus)
GLib.MainLoop().run()
