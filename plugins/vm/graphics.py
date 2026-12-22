"""Choose the same virgl transport for Create and cold Open."""
from pathlib import Path
import sys
from subprocess import PIPE, run
from xml.dom import minidom

MESA = {"amdgpu", "i915", "xe", "nouveau"}


def render_nodes():
    for path in sorted(Path("/dev/dri/by-path").glob("*-render")):
        if path.exists():
            device = Path("/sys/class/drm") / path.resolve().name / "device"
            yield str(path), (device / "driver").resolve().name


def transport(nodes):
    # SPICE GL passes DMA-BUFs directly to the viewer. A proprietary
    # NVIDIA viewer may fail to import frames from a Mesa render node.
    nodes = list(nodes)
    mesa = next((path for path, driver in nodes if driver in MESA), None)
    if mesa:
        return mesa, any(driver == "nvidia" for _, driver in nodes)
    return (nodes[0][0] if nodes else None), False


def create_args(node, separate):
    if not node:
        return ["--graphics", "spice"]
    args = ["--video", "virtio,accel3d=yes", "--graphics"]
    if separate:
        return args + ["spice,listen=none", "--graphics", f"egl-headless,gl.rendernode={node}"]
    return args + [f"spice,listen=none,gl.enable=yes,gl.rendernode={node}"]


def upgrade(xml, node, separate):
    """Return one complete definition, or None to leave this guest alone."""
    if not node:
        return None
    doc = minidom.parseString(xml)
    if any("win" in os.getAttribute("id").lower()
           for os in doc.getElementsByTagNameNS("*", "os")):
        return None
    devices = doc.getElementsByTagName("devices")[0]
    graphics = devices.getElementsByTagName("graphics")
    videos = devices.getElementsByTagName("video")
    if len(graphics) != 1 or len(videos) != 1:
        return None
    spice = graphics[0]
    if (spice.getAttribute("type") != "spice" or spice.hasAttribute("passwd")
            or spice.hasAttribute("listen") or spice.hasAttribute("socket")):
        return None
    models = videos[0].getElementsByTagName("model")
    if len(models) != 1:
        return None
    model = models[0]
    gl = spice.getElementsByTagName("gl")
    if model.getAttribute("type") == "qxl":
        # Preserve the existing cold upgrade of legacy QXL guests.
        for attr in ("ram", "vram", "vram64", "vgamem", "device"):
            if model.hasAttribute(attr):
                model.removeAttribute(attr)
        model.setAttribute("type", "virtio")
        accel = model.getElementsByTagName("acceleration")
        acceleration = accel[0] if accel else model.appendChild(doc.createElement("acceleration"))
        acceleration.setAttribute("accel3d", "yes")
        for attr in ("autoport", "port", "tlsPort", "listen"):
            if spice.hasAttribute(attr):
                spice.removeAttribute(attr)
        for listen in list(spice.getElementsByTagName("listen")):
            spice.removeChild(listen)
        spice.appendChild(doc.createElement("listen")).setAttribute("type", "none")
    else:
        # Only migrate the old local SPICE GL layout. Respect explicit 2D.
        if not separate or model.getAttribute("type") != "virtio":
            return None
        listen = spice.getElementsByTagName("listen")
        accel = model.getElementsByTagName("acceleration")
        if not (len(listen) == 1 and listen[0].getAttribute("type") == "none"
                and gl and gl[0].getAttribute("enable") == "yes"
                and accel and accel[0].getAttribute("accel3d") == "yes"):
            return None
    if gl:
        spice.removeChild(gl[0])
    target = spice
    if separate:
        target = devices.appendChild(doc.createElement("graphics"))
        target.setAttribute("type", "egl-headless")
    render = target.appendChild(doc.createElement("gl"))
    if not separate:
        render.setAttribute("enable", "yes")
    render.setAttribute("rendernode", node)
    return doc.documentElement.toxml()


if __name__ == "__main__":
    settings = transport(render_nodes())
    if sys.argv[1] == "create":
        print(*create_args(*settings), sep="\n")
    elif sys.argv[1] == "upgrade":
        name = sys.argv[2]
        xml = run(["virsh", "dumpxml", "--inactive", "--security-info", name],
                  check=True, stdout=PIPE).stdout
        updated = upgrade(xml, *settings)
        if updated:
            run(["virsh", "define", "--validate", "/dev/stdin"],
                input=updated.encode(), check=True)
