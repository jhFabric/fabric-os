# Files

The plugin brings Nautilus with GVfs for phones (MTP) and network shares
(SMB), and ffmpegthumbnailer for video thumbnails, and binds META+E to a new
Nautilus window (`hypr.lua`). Nautilus mounts drives and shares on demand
when they are clicked, so no automounter runs.

Without it, folders open in whatever file manager is the default for
`inode/directory`; a recording's "Show in folder" falls back to that.
