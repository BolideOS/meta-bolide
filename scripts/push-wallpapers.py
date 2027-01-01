#!/usr/bin/env python3
"""Make the watch's wallpapers match a folder on this computer.

    ANDROID_SERIAL=<watch> push-wallpapers.py            # mirror the folder
    push-wallpapers.py --check                           # only check the pictures

A picture added to the folder is added to the watch, a picture deleted from it
is deleted from the watch. One deleted on the watch, by holding it in the
wallpaper picker, is moved to deleted/ in the folder. The folder is
../../wallpapers next to this repository, $BOLIDE_WALLPAPERS, or the argument.
"""
import argparse
import hashlib
import os
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
from pathlib import Path

from PIL import Image, ImageOps

# The largest screen AsteroidOS supports is 480x480 (LG Watch Urbane 2). The
# shell draws the wallpaper larger than the screen, to move it on a swipe.
SIZE = 512
# Side lengths of the previews in the wallpaper and watch face pickers.
PREVIEWS = (227, 200, 180, 160, 140)
PICTURES = {".jpg", ".jpeg", ".png", ".webp"}
IGNORED = {".txt", ".md"}
REMOTE = "/usr/share/bolide-shell/wallpapers"
# The names this script gave the watch, to notice what was deleted there.
GIVEN = "given.txt"
# The watch's user, who may delete pictures.
USER = 1000
KEY = "/desktop/bolide/background-filename"
DEFAULT = "000-flatmesh.jpg"
SESSION = ("XDG_RUNTIME_DIR=/run/user/1000 "
           "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus")


class PushError(Exception):
    pass


def default_folder():
    return Path(os.environ.get("BOLIDE_WALLPAPERS")
                or Path(__file__).resolve().parents[2] / "wallpapers")


def slug(stem):
    return re.sub(r"[^A-Za-z0-9._-]+", "-", stem).strip("-.") or "wallpaper"


def scan(folder):
    """The pictures and scenes to send as {name on the watch: source}."""
    if not folder.is_dir():
        raise PushError(f"There is no wallpaper folder at {folder}.")
    files, problems, wrong = {}, [], []
    for path in sorted(folder.iterdir()):
        kind = path.suffix.lower()
        if path.name.startswith(".") or path.is_dir() or kind in IGNORED:
            continue
        if kind != ".qml" and kind not in PICTURES:
            problems.append(f"{path.name}: use a JPG, PNG or WebP picture")
            continue
        name = slug(path.stem) + (".qml" if kind == ".qml" else ".jpg")
        if name in files:
            problems.append(f"{path.name}: same name as {files[name].name}")
            continue
        files[name] = path
        if kind == ".qml":
            continue
        try:
            with Image.open(path) as image:
                image.load()
                size = ImageOps.exif_transpose(image).size
        except Exception as error:
            problems.append(f"{path.name}: can't be read ({error})")
            continue
        if size != (SIZE, SIZE):
            wrong.append(f"{path.name}: is {size[0]}x{size[1]}, "
                         f"must be {SIZE}x{SIZE}")
    for name, path in files.items():
        if name.endswith(".qml") and name[:-4] + ".jpg" not in files:
            problems.append(f"{path.name}: needs a picture with the same name")
    if wrong or problems:
        lines = ["Nothing was sent to the watch. These wallpapers need fixing:"]
        lines += ["  " + line for line in wrong + problems]
        if wrong:
            lines += [
                f"Every wallpaper has to be exactly {SIZE}x{SIZE} pixels, which "
                "covers the largest screen AsteroidOS supports.",
                "AI agents: stop here, show this list to the user and ask them "
                "to fix the size. Don't crop, scale, move or skip a picture "
                "yourself."]
        raise PushError("\n".join(lines))
    if not files:
        # An empty folder is more likely a mistake than a wish for no pictures.
        raise PushError(f"There are no wallpapers in {folder}; "
                        "the watch was left alone.")
    return files


def as_rgb(path):
    image = ImageOps.exif_transpose(Image.open(path))
    if image.mode in ("RGBA", "LA", "PA") or "transparency" in image.info:
        image = image.convert("RGBA")
        black = Image.new("RGBA", image.size, (0, 0, 0, 255))
        image = Image.alpha_composite(black, image)
    return image.convert("RGB")


def is_plain_jpeg(path):
    with Image.open(path) as image:
        return (image.format == "JPEG" and image.mode in ("RGB", "L")
                and image.getexif().get(0x0112, 1) == 1)


def stage(files, target):
    """Write the directory the watch should have to target."""
    for size in ("full", *map(str, PREVIEWS)):
        (target / size).mkdir(parents=True)
    for name, path in files.items():
        full = target / "full" / name
        if name.endswith(".qml") or is_plain_jpeg(path):
            shutil.copyfile(path, full)
        else:
            as_rgb(path).save(full, quality=92, optimize=True)
        if name.endswith(".jpg"):
            image = as_rgb(path)
            for size in PREVIEWS:
                image.resize((size, size), Image.LANCZOS).save(
                    target / str(size) / name, quality=88, optimize=True)
    (target / GIVEN).write_text("".join(name + "\n" for name in sorted(files)))


def manifest(root):
    return {str(p.relative_to(root)): hashlib.md5(p.read_bytes()).hexdigest()
            for p in root.rglob("*") if p.is_file()}


class Watch:
    def __init__(self):
        if not os.environ.get("ANDROID_SERIAL"):
            raise PushError("Set ANDROID_SERIAL to the watch.")

    def adb(self, *args):
        result = subprocess.run(["adb", *args], stdin=subprocess.DEVNULL,
                                capture_output=True, text=True, timeout=180)
        if result.returncode:
            raise PushError(f"adb failed: {(result.stderr or result.stdout).strip()}")
        return result.stdout.replace("\r", "")

    def shell(self, script):
        # Older adbd versions don't report the exit status.
        output = self.adb("shell", f"( set -e\n{script}\n) && echo __done")
        if not output.endswith("__done\n"):
            raise PushError(f"The watch reported: {output.strip() or 'an error'}")
        return output[:-len("__done\n")]

    def user(self, command):
        return self.shell(f"su - ceres -c '{SESSION} {command}' </dev/null").strip()

    def manifest(self):
        output = self.shell(
            f"cd {REMOTE} 2>/dev/null || exit 0\nfind . -type f -exec md5sum {{}} +")
        return {name[2:]: digest for digest, name in
                (line.split(None, 1) for line in output.splitlines())}

    def given(self):
        return self.shell(f"cat {REMOTE}/{GIVEN} 2>/dev/null || true")

    def replace(self, staged, count):
        with tempfile.NamedTemporaryFile(suffix=".tar") as archive:
            with tarfile.open(archive.name, "w") as tar:
                tar.add(staged, arcname=".", filter=self.permissions)
            self.adb("push", archive.name, "/tmp/bolide-wallpapers.tar")
        # The old folder stays in place until the new one is complete.
        self.shell(f"""
            trap 'rm -rf /tmp/bolide-wallpapers.tar {REMOTE}.new' EXIT
            [ -d {REMOTE} ] || [ ! -d {REMOTE}.old ] || mv {REMOTE}.old {REMOTE}
            rm -rf {REMOTE}.new {REMOTE}.old
            mkdir -p {REMOTE}.new
            tar -xf /tmp/bolide-wallpapers.tar -C {REMOTE}.new
            [ "$(find {REMOTE}.new -type f | wc -l)" -eq {count} ]
            sync
            [ ! -d {REMOTE} ] || mv {REMOTE} {REMOTE}.old
            mv {REMOTE}.new {REMOTE}
            rm -rf {REMOTE}.old
            sync""")

    @staticmethod
    def permissions(info):
        # Deleting a file takes a writable directory, not a writable file.
        info.uid = info.gid = USER if info.isdir() and info.name != "." else 0
        info.uname = info.gname = ""
        info.mode = 0o755 if info.isdir() else 0o644
        return info


def selected(value):
    """The file a saved wallpaper setting shows, or None for a plain colour."""
    value = value.strip().strip("'\"")
    if not value:
        return DEFAULT
    match = re.search(r"/wallpapers/full/([^/]+)$", value)
    return match.group(1) if match else None


def replacement(files):
    if DEFAULT in files:
        return f"file://{REMOTE}/full/{DEFAULT}"
    return "solid:#000000"


def put_aside(path):
    """Move a picture to deleted/ without replacing one that is there."""
    folder = path.parent / "deleted"
    folder.mkdir(exist_ok=True)
    target, number = folder / path.name, 2
    while target.exists():
        target = folder / f"{path.stem}-{number}{path.suffix}"
        number += 1
    path.rename(target)


def without_deleted(files, watch, present, out):
    """The files less those deleted on the watch, which are put aside."""
    given = set(watch.given().split())
    gone = {name for name in given if "full/" + name not in present}
    if gone == given:
        # Nothing given is left: that was no single picture being deleted.
        return files
    for name in sorted(gone & set(files)):
        put_aside(files[name])
        out(f"{name} was deleted on the watch; it is now in "
            f"{files[name].parent / 'deleted'}")
    files = {name: path for name, path in files.items() if name not in gone}
    if not files:
        raise PushError("There are no wallpapers left to send.")
    return files


def push(files, watch, out=print):
    present = watch.manifest()
    files = without_deleted(files, watch, present, out)
    with tempfile.TemporaryDirectory() as directory:
        staged = Path(directory) / "wallpapers"
        stage(files, staged)
        wanted = manifest(staged)
        if wanted == present:
            out(f"Already up to date: {len(files)} files.")
            return
        old = {n[5:] for n in present if n.startswith("full/")}
        watch.replace(staged, len(wanted))
        if watch.manifest() != wanted:
            raise PushError("The wallpapers on the watch are not complete. "
                            "Run this again.")
    for name in sorted(set(files) - old):
        out(f"added    {name}")
    for name in sorted(old - set(files)):
        out(f"removed  {name}")
    changed = {n for n in old & set(files)
               if present["full/" + n] != wanted["full/" + n]}
    for name in sorted(changed):
        out(f"changed  {name}")

    current = selected(watch.user(f"dconf read {KEY}"))
    if current and current not in files:
        value = replacement(files)
        watch.user(f"dconf write {KEY} \"\\\"{value}\\\"\"")
        out(f"{current} was in use; the watch now shows "
            + (DEFAULT if value.startswith("file:") else "plain black") + ".")
    elif current in changed:
        # The shell keeps the picture it has loaded.
        watch.user("systemctl --user restart bolide-shell")
    out(f"The watch has the {len(files)} files of the folder.")


def main():
    parser = argparse.ArgumentParser(
        description="Make the watch's wallpapers match a folder.")
    parser.add_argument("folder", nargs="?", type=Path, default=default_folder())
    parser.add_argument("--check", action="store_true",
                        help="only check the pictures, no watch needed")
    options = parser.parse_args()
    try:
        files = scan(options.folder)
        if options.check:
            print(f"All {len(files)} files in {options.folder} are fine.")
        else:
            push(files, Watch())
    except PushError as error:
        sys.exit(f"ERROR: {error}")
    except subprocess.TimeoutExpired:
        sys.exit("ERROR: the watch did not answer.")


if __name__ == "__main__":
    main()
