"""Exercise release verification using inert bytes, without Swift or a browser."""
import base64
import contextlib
import gzip
import hashlib
import importlib.util
import io
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zlib


source = Path(__file__).resolve().parents[1] / "build.py"
spec = importlib.util.spec_from_file_location("portable", source)
portable = importlib.util.module_from_spec(spec)
spec.loader.exec_module(portable)


class ReleaseTests(unittest.TestCase):
    version = portable.read(portable.ROOT / "VERSION").strip()
    binary = b"\0asm\x01\0\0\0"

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        work = Path(folder.name)
        self.html = work / f"OneclickAI-{self.version}-offline.html"
        self.sidecar = self.html.with_suffix(".html.sha256")
        pin = work / "engine.sha256"
        pin.write_bytes((hashlib.sha256(self.binary).hexdigest() + "  engine.wasm\n").encode("ascii"))
        for name, value in (("ENGINE_PIN", pin), ("export_review", self.stub)):
            swap = patch.object(portable, name, value)
            swap.start()
            self.addCleanup(swap.stop)
        self.stub(work)
        self.packed = gzip.compress(self.binary, mtime=0)
        self.page = portable.render(work, self.packed, len(self.binary), self.version)
        self.save(self.page)

    @staticmethod
    def stub(folder):
        for ext in ("css", "html", "js"):
            (folder / ("review." + ext)).write_bytes(b"example")

    def save(self, data):
        self.html.write_bytes(data)
        checksum = hashlib.sha256(data).hexdigest() + "  " + self.html.name + "\n"
        self.sidecar.write_bytes(checksum.encode("ascii"))

    def verify(self):
        with contextlib.redirect_stdout(io.StringIO()):
            return portable.verify(self.html, self.version, self.html.name)

    def test_intact_pair(self):
        self.assertEqual(self.verify(), self.page)

    def test_screenshots_use_verified_bytes_only(self):
        args = ["build.py", "--screenshots", str(self.html)]
        with contextlib.ExitStack() as stack:
            show = stack.enter_context(patch.object(portable, "screenshots"))
            stack.enter_context(patch("sys.argv", args))
            stack.enter_context(contextlib.redirect_stdout(io.StringIO()))
            self.save(self.page + b"<script></script>")
            with self.assertRaisesRegex(SystemExit, "interface"):
                portable.main()
            show.assert_not_called()
            self.save(self.page)
            portable.main()
            show.assert_called_once_with(self.page)

    def test_missing_or_incorrect_checksum(self):
        self.sidecar.unlink()
        with self.assertRaisesRegex(SystemExit, "checksum"):
            self.verify()
        self.sidecar.write_bytes(b"0" * 64 + b"  " + self.html.name.encode("ascii") + b"\n")
        with self.assertRaisesRegex(SystemExit, "checksum"):
            self.verify()

    def test_replacing_interface_and_checksum(self):
        for change in (self.page + b"<script></script>", self.page.replace(b"example", b"altered"),
                       self.page.replace(b"form-action 'none'", b"form-action *")):
            self.save(change)
            with self.assertRaisesRegex(SystemExit, "interface"):
                self.verify()

    def test_replacing_module_and_checksum(self):
        data = self.binary + b"\0\1\0"  # an empty custom section
        html = self.page.replace(b'data-size="8"', b'data-size="11"')
        self.save(html.replace(base64.b64encode(self.packed), base64.b64encode(gzip.compress(data))))
        with self.assertRaisesRegex(SystemExit, "engine.sha256"):
            self.verify()

    def test_bad_length_header_or_compression(self):
        for data in (b"", self.packed[:-1], self.packed + gzip.compress(b""), gzip.compress(b"x" * 8),
                     gzip.compress(self.binary[:-1]), gzip.compress(self.binary + b"x" * 100_000)):
            with self.subTest(length=len(data)):
                self.save(self.page.replace(base64.b64encode(self.packed), base64.b64encode(data)))
                with self.assertRaises((SystemExit, ValueError, zlib.error)):
                    self.verify()

    def test_ambiguous_size_or_multiple_modules(self):
        for data in (self.page * 2, self.page.replace(b'data-size="8"', b'data-size="009"'),
                     self.page.replace(b'data-size="8"', b'data-size="8388609"')):
            self.save(data)
            with self.assertRaisesRegex(SystemExit, "module"):
                self.verify()


if __name__ == "__main__":
    unittest.main()
