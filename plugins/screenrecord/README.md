# Screen recording

`fabric-screenrecord` starts and stops a recording with the same key,
META+SHIFT+B. Starting asks what to record: click a monitor or drag a
region. The video is written by gpu-screen-recorder to
`~/Videos/Screenrecordings` as MP4 at 60 fps, with the pointer and without
sound (`--audio` records what the speakers play). While it records, the
bar shows a red dot that stops it too; the notification at the end offers
Open and Show in folder.
