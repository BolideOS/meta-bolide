import importlib.util
import tempfile
import unittest
from pathlib import Path

from PIL import Image

SCRIPT = Path(__file__).resolve().parents[1] / "push-wallpapers.py"
spec = importlib.util.spec_from_file_location("push_wallpapers", SCRIPT)
wallpapers = importlib.util.module_from_spec(spec)
spec.loader.exec_module(wallpapers)


class FakeWatch:
    def __init__(self, files=None, selection=""):
        self.files, self.selection, self.commands = files or {}, selection, []

    def manifest(self):
        return dict(self.files)

    def replace(self, staged, count):
        self.files = wallpapers.manifest(staged)
        assert len(self.files) == count

    def user(self, command):
        self.commands.append(command)
        return self.selection if "dconf read" in command else ""


class PushWallpapersTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.folder = Path(directory.name)

    def picture(self, name, size=(512, 512), mode="RGB", color="red", **options):
        Image.new(mode, size, color).save(self.folder / name, **options)

    def push(self, watch):
        lines = []
        wallpapers.push(wallpapers.scan(self.folder), watch, lines.append)
        return lines

    def test_wrong_sizes_are_all_named_and_nothing_is_sent(self):
        self.picture("good.jpg")
        self.picture("small.png", (320, 360))
        self.picture("large.webp", (1024, 1024))
        with self.assertRaises(wallpapers.PushError) as raised:
            wallpapers.scan(self.folder)
        message = str(raised.exception)
        self.assertIn("small.png: is 320x360, must be 512x512", message)
        self.assertIn("large.webp: is 1024x1024, must be 512x512", message)
        self.assertNotIn("good.jpg", message)
        self.assertIn("ask them to fix the size", message)

    def test_unusable_files_are_errors(self):
        (self.folder / "broken.jpg").write_bytes(b"not a picture")
        (self.folder / "photo.heic").write_bytes(b"")
        (self.folder / "scene.qml").write_text("Item {}")
        self.picture("a b.png")
        self.picture("a-b.jpg")
        with self.assertRaises(wallpapers.PushError) as raised:
            wallpapers.scan(self.folder)
        for name in ("broken.jpg", "photo.heic", "scene.qml", "a-b.jpg"):
            self.assertIn(name + ":", str(raised.exception))

    def test_an_empty_or_missing_folder_never_clears_the_watch(self):
        (self.folder / "README.txt").write_text("notes")
        for folder in (self.folder, self.folder / "missing"):
            with self.assertRaises(wallpapers.PushError):
                wallpapers.scan(folder)

    def test_the_watch_mirrors_the_folder(self):
        self.picture("000-flatmesh.jpg")
        self.picture("My photo (1).png", mode="RGBA", color=(255, 255, 255, 0))
        (self.folder / "000-flatmesh.qml").write_text("Item {}")
        watch = FakeWatch({"full/old.jpg": "x", "160/old.jpg": "x"},
                          "'file:///usr/share/bolide-shell/wallpapers/full/old.jpg'")
        lines = self.push(watch)
        self.assertIn("added    My-photo-1.jpg", lines)
        self.assertIn("removed  old.jpg", lines)
        self.assertEqual(
            {n for n in watch.files if n.startswith("full/")},
            {"full/000-flatmesh.jpg", "full/000-flatmesh.qml", "full/My-photo-1.jpg"})
        self.assertEqual({n.split("/")[0] for n in watch.files if "My-photo" in n},
                         {"full", "227", "200", "180", "160", "140"})
        # The wallpaper in use was deleted.
        self.assertIn("full/000-flatmesh.jpg", watch.commands[-1])
        self.assertIn("dconf write", watch.commands[-1])

        watch.selection = "'solid:#000000'"
        self.assertEqual(self.push(watch), ["Already up to date: 3 files."])

    def test_the_shell_reloads_only_a_changed_wallpaper_in_use(self):
        self.picture("a.jpg")
        self.picture("b.jpg")
        watch = FakeWatch(selection="'file:///x/wallpapers/full/a.jpg'")
        self.push(watch)
        self.picture("b.jpg", color="blue")
        self.push(watch)
        self.assertFalse([c for c in watch.commands if "restart" in c])
        self.picture("a.jpg", color="blue")
        self.push(watch)
        self.assertTrue([c for c in watch.commands if "restart" in c])
        # Without the default picture a deleted one leaves plain black.
        (self.folder / "a.jpg").unlink()
        self.push(watch)
        self.assertIn("solid:#000000", watch.commands[-1])

    def test_transparent_and_rotated_pictures_become_plain_jpegs(self):
        self.picture("clear.png", mode="RGBA", color=(255, 255, 255, 0))
        exif = Image.Exif()
        exif[0x0112] = 6
        self.picture("turned.jpg", exif=exif)
        target = self.folder / "staged"
        wallpapers.stage(wallpapers.scan(self.folder), target)
        with Image.open(target / "full" / "clear.jpg") as image:
            self.assertEqual((image.format, image.getpixel((9, 9))), ("JPEG", (0, 0, 0)))
        with Image.open(target / "full" / "turned.jpg") as image:
            self.assertEqual(image.getexif().get(0x0112, 1), 1)


if __name__ == "__main__":
    unittest.main()
