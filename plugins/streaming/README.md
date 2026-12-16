# Streaming

TIDAL, Spotify, YouTube Music or Apple Music play without a window on a workspace:
`fabric-streaming` starts the service on its first use, as its desktop app
when installed (`tidal-hifi`, `spotify-launcher`), otherwise as a web app,
and parks it in the hidden special workspace `streaming`. META+SHIFT+M or
the logo in the media panel brings it in as an overlay to log in or pick
music. The media widget controls it like any player (MPRIS). Fabric keeps
no credentials. The service is chosen in Menu › Setup › Accounts › Streaming
services › Default service.

Menu › Setup › Accounts › Streaming services opens each service to log in
(the login happens in the service's own window; Fabric keeps no
credentials) and holds *Default service*, the one META+SHIFT+M and the
media panel open. Apple Music has no Linux app: it runs as a web app, which
needs the browser's DRM (Widevine) switched on to play.
