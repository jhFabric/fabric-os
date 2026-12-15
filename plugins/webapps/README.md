# Web apps

A web app is a site in a window of its own, run by Firefox through
PWAsForFirefox (`firefoxpwa`). Menu › Apps › Install › Web App
(`fabric-webapp-install`) asks for a name and an address; the site's web
app manifest gives icon and scope. All web apps share one Firefox profile
without PWAsForFirefox's title bar; links that leave the site open in the
default browser. Menu › Apps › Remove › Web App uninstalls them.
`fabric-webapp-launch` opens a link in its web app when there is one, and
Zoom meeting links open in Zoom's web client.

The plugin requires `browser`: removing Firefox removes the web apps too.
