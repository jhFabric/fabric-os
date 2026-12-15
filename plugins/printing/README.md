# Printing

The plugin brings CUPS with its filters and the PolicyKit helper that lets
the print dialogs add printers. CUPS is socket-activated: `cups.socket` is
enabled when the plugin is installed (`fabric-plugin install`, or
`fabric-setup` on a new system), so the print service starts only when
something prints. Network printers are found through IPP Everywhere and
mDNS (Avahi, part of the core).
