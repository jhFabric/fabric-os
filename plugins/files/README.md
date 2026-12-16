# Files

The plugin brings Nautilus with GVfs for phones (MTP), network shares
(SMB) and servers over SSH (SFTP: Other Locations › `sftp://host`), and
ffmpegthumbnailer for video thumbnails, and binds META+E to a new Nautilus
window (`hypr.lua`). Nautilus mounts drives and shares on demand when they
are clicked, so no automounter runs. Starred files and bookmarks are
Nautilus's own (the star in a file's properties, Starred in the sidebar).

Without it, folders open in whatever file manager is the default for
`inode/directory`; a recording's "Show in folder" falls back to that.

## The right-click additions

`nautilus/fabric-files.py`, a nautilus-python extension, adds to the
context menu instead of a patched Nautilus:

| Entry | On | What it does |
|---|---|---|
| Folder colour › | folders | One of Yaru's accent folders (blue, Prussian green, sage, olive, yellow, brown, red, magenta, purple), or Default again |
| Emblem › | files and folders | A badge on the icon: Important, Favourite, Done, New, Shared with people, Read only; choosing it again removes it, None removes all |
| Open in terminal | one folder, or the folder's background | The default terminal (`xdg-terminal-exec`) in that folder |
| Open as administrator | one folder, or the background | The folder through `admin://`; the password prompt is Fabric's |

Colours and emblems are GVfs metadata (`metadata::custom-icon`,
`metadata::emblems`): they stay with the file on this machine, not on a
share, a copy to another machine or a backup. Nautilus shows a changed
colour only after a change event, so the extension sets the folder's times
to their own values (its modification time stays).

## Searching inside files

Nautilus finds file names by itself; words inside files only through
GNOME's indexer, localsearch, which never starts in a Hyprland session (its
unit wants `XDG_SESSION_CLASS=user`). Menu › Setup › Plugins ›
Fabric-Core › Files › **Search inside files** (`fabric-file-search on|off`) starts it with
the session, or stops it and deletes its index; it is off until switched
on. **Search locations** chooses the folders it covers (localsearch's
`index-recursive-directories`, Home by default).

Nautilus's "Search Settings" button opens that page: Nautilus asks GNOME
Settings over D-Bus, and `fabric-gnome-settings` answers in its place
(`dbus/fabric-gnome-settings.service`). Panels Fabric has no page for get a
note; with GNOME Settings installed, it gets the call.
