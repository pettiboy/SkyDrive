"""Package the reviewed SkyDrive Mac ZIP without changing the app or using Finder."""
import argparse
from contextlib import contextmanager
import hashlib
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from urllib.request import urlopen

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "landing/assets"
APP = "SkyDrive.app"
POSITIONS = {APP: (173, 178), "Applications": (507, 178)}
WINDOW = "{{180, 135}, {680, 450}}"
# Pure-Python build dependencies. Import the pinned wheels directly, without installation.
WHEELS = {
    "48/9d/ced6d5b2d74d6b30e8afbb384fe7425e521ce963053a72984865aa6a326c/ds_store-1.3.4-py3-none-any.whl":
        "6d8ae662921846c96b03c244a92aab19a5b4fb3d9cada118fc83cace9250f049",
    "ef/5f/27dfff0e5ae012b4ddcf9db0357f64d51213b881dcef7d9acdedbf5ba42b/mac_alias-2.2.4-py3-none-any.whl":
        "c20f95f75d7f966dd8ea2f84c317d4ff4abee0db9cc8a13b454891c15aa04226",
}


def require(ok, message):
    if not ok:
        raise RuntimeError(message)


def digest(file):
    return hashlib.sha256(file.read_bytes()).hexdigest()


def run(*args):
    subprocess.run(args, check=True)


def dependencies(work):
    for path, sha in WHEELS.items():
        wheel = work / Path(path).name
        with urlopen("https://files.pythonhosted.org/packages/" + path, timeout=60) as data:
            wheel.write_bytes(data.read())
        require(digest(wheel) == sha, "Build dependency checksum mismatch")
        sys.path.insert(0, str(wheel))


@contextmanager
def mounted(image, volume, readonly=False):
    mode = "-readonly" if readonly else "-readwrite"
    run("hdiutil", "attach", "-nobrowse", "-noautoopen", mode, "-mountpoint", volume, image)
    try:
        yield
    finally:
        run("hdiutil", "detach", volume)


def layout(volume, work):
    from ds_store import DSStore
    from mac_alias import Alias

    (volume / ".background").mkdir()
    background = volume / ".background/install.tiff"
    run("tiffutil", "-cathidpicheck", work / "background-1.tiff",
        work / "background-2.tiff", "-out", background)
    image_alias = Alias.for_file(str(background))
    image_alias.volume.posix_path = "/Volumes/SkyDrive"
    with DSStore.open(str(volume / ".DS_Store"), "w+") as store:
        root = store["."]
        root["vSrn"] = ("long", 1)
        root["icvl"] = ("type", b"icnv")
        root["bwsp"] = {
            "WindowBounds": WINDOW, "ShowStatusBar": False, "ShowTabView": False,
            "ShowToolbar": False, "ShowPathbar": False, "ShowSidebar": False,
            "ShowIconPreview": True, "ContainerShowSidebar": False, "SidebarWidth": 0,
        }
        root["icvp"] = {
            "viewOptionsVersion": 1, "backgroundType": 2,
            "backgroundImageAlias": image_alias.to_bytes(),
            "arrangeBy": "none", "iconSize": 112.0, "textSize": 14.0,
            "gridOffsetX": 0.0, "gridOffsetY": 0.0, "gridSpacing": 100.0,
            "scrollPositionX": 0.0, "scrollPositionY": 0.0,
            "showItemInfo": False, "showIconPreview": True, "labelOnBottom": True,
        }
        for filename, position in POSITIONS.items():
            store[filename]["Iloc"] = position


def files(root):
    entries = {}
    for f in root.rglob("*"):
        require(not f.is_symlink(), f"Unexpected link in app: {f}")
        entries[f.relative_to(root)] = digest(f) if f.is_file() else None
    return entries


def verify(volume, original):
    from ds_store import DSStore
    from mac_alias import Alias

    require({p.name for p in volume.iterdir() if not p.name.startswith(".")} == set(POSITIONS),
            "Unexpected visible items")
    require((volume / "Applications").readlink() == Path("/Applications"), "Wrong drop target")
    require(files(volume / APP) == files(original), "App differs from reviewed ZIP")
    run("codesign", "--verify", "--deep", "--strict", "--verbose=1", volume / APP)
    with DSStore.open(str(volume / ".DS_Store"), "r") as store:
        for filename, position in POSITIONS.items():
            require(tuple(store[filename]["Iloc"]) == position, "Icon location mismatch")
        require(store["."]["icvl"][1] == b"icnv", "Wrong Finder view")
        require(store["."]["bwsp"]["WindowBounds"] == WINDOW, "Window size mismatch")
        alias = Alias.from_bytes(store["."]["icvp"]["backgroundImageAlias"])
        require(alias.target.posix_path == "/.background/install.tiff", "Missing background alias")
        require((volume / ".background/install.tiff").stat().st_ino == alias.target.cnid,
                "Background file ID mismatch")


def build(archive, work):
    output = archive.with_suffix(".dmg")
    require(not output.exists(), f"Already exists: {output}")
    hashes = (ROOT / "landing/downloads.sha256").read_text().splitlines()
    require(f"{digest(archive)}  {archive.name}" in hashes, "Unrecognized Mac ZIP")
    dependencies(work)
    run("ditto", "-x", "-k", archive, work / "source")
    original = work / "source" / APP
    run("codesign", "--verify", "--deep", "--strict", original)
    run("swift", ROOT / "scripts/skydrive_dmg.swift", ASSETS, work)
    raw, compressed, volume = work / "raw.dmg", work / "preview.dmg", work / "SkyDrive"
    run("hdiutil", "create", "-size", "128m", "-fs", "HFS+", "-volname", "SkyDrive", raw)
    with mounted(raw, volume):
        run("ditto", original, volume / APP)
        (volume / "Applications").symlink_to("/Applications")
        shutil.copyfile(original / "Contents/Resources/crossedesk.icns", volume / ".VolumeIcon.icns")
        run("SetFile", "-a", "C", volume)
        layout(volume, work)
    run("hdiutil", "convert", raw, "-format", "UDZO", "-imagekey", "zlib-level=9", "-o", compressed)
    run("hdiutil", "verify", compressed)
    with mounted(compressed, volume, readonly=True):
        verify(volume, original)
    with compressed.open("rb") as src, output.open("xb") as dest:
        shutil.copyfileobj(src, dest)
    print(f"{digest(output)}  {output.name}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("zip", type=Path, help="Reviewed Mac release ZIP")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="skydrive-dmg-") as temporary:
        build(args.zip.resolve(), Path(temporary).resolve())
