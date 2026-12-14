"""Portable failure cases for evidence selection/packaging; not simulator tests."""
import pathlib
import hashlib
import json
import subprocess
import sys
import struct
import tempfile
import unittest
from unittest import mock
import zlib
from release_captures import choose_device, inspect_frames, package_frames, png_dimensions, verify_packet, FRAMES


def png_header(width=1206, height=2622):
    chunk = b'IHDR' + struct.pack('>IIBBBBB', width, height, 8, 2, 0, 0, 0)
    return b'\x89PNG\r\n\x1a\n' + struct.pack('>I', 13) + chunk + struct.pack('>I', zlib.crc32(chunk))


class CaptureEvidenceTests(unittest.TestCase):
    def test_selects_requested_class_without_smaller_or_old_runtime_fallback(self):
        devices = {'com.apple.CoreSimulator.SimRuntime.iOS-26-2': [
            dict(name=name, udid=name, isAvailable=True) for name in
            ['iPhone SE (3rd generation)', 'iPhone 16 Pro', 'iPhone 16 Pro Max', 'iPad Pro 13-inch (M4)']]}
        for profile, name in [('iphone-medium', 'iPhone 16 Pro'), ('iphone-large', 'iPhone 16 Pro Max'), ('ipad-13', 'iPad Pro 13-inch (M4)')]:
            self.assertEqual(choose_device(devices, profile)[1], name)
        for invalid in [{}, {'com.apple.CoreSimulator.SimRuntime.iOS-18-5': devices[next(iter(devices))]},
                        {'com.apple.CoreSimulator.SimRuntime.iOS-26-2': [dict(name='iPad mini', udid='wrong', isAvailable=True)]}]:
            with self.assertRaises(ValueError):
                choose_device(invalid, 'ipad-13')

    def test_audit_requires_six_unique_native_size_files_and_rejects_escape(self):
        with tempfile.TemporaryDirectory() as temp:
            root = pathlib.Path(temp)
            manifest = [{'attachments': []}]
            for i, name in enumerate(FRAMES):
                filename = f'{i}.png'
                (root / filename).write_bytes(png_header())
                manifest[0]['attachments'].append(dict(exportedFileName=filename, suggestedHumanReadableName=name + '_0.png'))
            frames = inspect_frames(root, manifest, (1206, 2622))
            self.assertEqual(len(frames), 6)
            self.assertEqual(len(frames[0]['sha256']), 64)
            with self.assertRaises(ValueError):
                inspect_frames(root, manifest, (2064, 2752))
            with self.assertRaises(ValueError):
                inspect_frames(root, [{'attachments': manifest[0]['attachments'][:-1]}], (1206, 2622))
            with self.assertRaises(ValueError):
                inspect_frames(root, manifest + manifest, (1206, 2622))
            manifest[0]['attachments'][0]['exportedFileName'] = '../outside.png'
            with self.assertRaises(ValueError):
                inspect_frames(root, manifest, (1206, 2622))

    def test_rejects_damaged_png_header_even_at_the_right_dimensions(self):
        data = png_header()
        self.assertEqual(png_dimensions(data), (1206, 2622))
        with self.assertRaisesRegex(ValueError, 'checksum'):
            png_dimensions(data[:-1] + bytes([data[-1] ^ 1]))
        with self.assertRaisesRegex(ValueError, 'IHDR'):
            png_dimensions(data[:8] + b'\0' * 4 + data[12:])

    def test_rejects_one_image_reused_as_multiple_frames(self):
        with tempfile.TemporaryDirectory() as temp:
            root = pathlib.Path(temp)
            (root / 'reused.png').write_bytes(png_header())
            manifest = [dict(exportedFileName='reused.png', suggestedHumanReadableName=frame)
                        for frame in FRAMES]
            with self.assertRaisesRegex(ValueError, 'distinct regular file'):
                inspect_frames(root, manifest, (1206, 2622))

    def test_package_missing_inputs_get_an_actionable_usage_error(self):
        script = pathlib.Path(__file__).with_name('release_captures.py')
        run = subprocess.run([sys.executable, str(script), 'package', '--profile', 'iphone-medium',
                              '--selection', 'unused.json'], text=True, capture_output=True)
        self.assertEqual(run.returncode, 2)
        self.assertIn('--attachments, --output, --commit', run.stderr)
        self.assertNotIn('Traceback', run.stderr)

    def test_failed_conversion_never_exposes_partial_review_packet(self):
        with tempfile.TemporaryDirectory() as temp:
            root = pathlib.Path(temp)
            output = root / 'review'
            def fail(staging, *_):
                (staging / 'leftover.png').write_bytes(b'incomplete')
                raise RuntimeError('Conversion interrupted')
            with mock.patch('release_captures.write_packet', side_effect=fail):
                with self.assertRaisesRegex(RuntimeError, 'interrupted'):
                    package_frames(output, root, [], 'a' * 40, {}, 'iphone-medium')
            self.assertEqual(list(root.iterdir()), [])

    def test_downloaded_packet_requires_exact_ref_and_unmodified_files(self):
        with tempfile.TemporaryDirectory() as temp:
            root = pathlib.Path(temp)
            originals = png_header()
            candidate = b'\xff\xd8test fixture\xff\xd9'
            frames = []
            for frame in FRAMES:
                (root / (frame + '.png')).write_bytes(originals)
                (root / (frame + '.jpg')).write_bytes(candidate)
                frames.append(dict(frame=frame, candidate=frame + '.jpg', width=1206, height=2622,
                                   sha256=hashlib.sha256(originals).hexdigest(),
                                   candidate_sha256=hashlib.sha256(candidate).hexdigest()))
            audit = dict(status='simulator-candidate-not-approved', source_commit='a' * 40, frames=frames,
                         selection=dict(profile='iphone-medium', device='iPhone 16 Pro'))
            (root / 'capture-audit.json').write_text(json.dumps(audit))
            self.assertEqual(verify_packet(root, 'a' * 40, 'iphone-medium'), audit)
            with self.assertRaisesRegex(ValueError, 'different source'):
                verify_packet(root, 'b' * 40, 'iphone-medium')
            (root / (FRAMES[0] + '.jpg')).write_bytes(candidate[:2] + b'changed' + candidate[-2:])
            with self.assertRaisesRegex(ValueError, 'hash mismatch'):
                verify_packet(root, 'a' * 40, 'iphone-medium')
