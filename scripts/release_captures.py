"""Package actual XCTest screenshots; never synthesize or resize review evidence."""
import argparse
import hashlib
import json
import pathlib
import re
import struct
import subprocess
import tempfile
import zlib
from ci_environment import select_simulator

PROFILES = {
    'iphone-medium': dict(names=['iPhone 16 Pro'], family='iPhone', pixels=(1206, 2622)),
    'iphone-large': dict(names=['iPhone 16 Pro Max'], family='iPhone', pixels=(1320, 2868)),
    'ipad-13': dict(names=['iPad Pro 13-inch (M4)', 'iPad Pro 13-inch (M5)'], family='iPad', pixels=(2064, 2752)),
}
FRAMES = ['Review-01-Welcome-simulator', 'Review-02-Home-before-check-in-simulator',
          'Review-03-Check-In-ratings-simulator', 'Review-04-Together-before-consent-simulator',
          'Review-05-Together-conversation-simulator', 'Review-06-Moments-simulator']


def choose_device(devices, profile):
    config = PROFILES[profile]
    filtered = {runtime: [d for d in entries if d['name'] in config['names']]
                for runtime, entries in devices.items()}
    return select_simulator(filtered, device_prefix=config['family'])


def attachment_records(value):
    if isinstance(value, dict):
        if 'exportedFileName' in value and 'suggestedHumanReadableName' in value:
            yield value
        for child in value.values():
            yield from attachment_records(child)
    elif isinstance(value, list):
        for child in value:
            yield from attachment_records(child)


def png_dimensions(data):
    if (len(data) < 33 or data[:8] != b'\x89PNG\r\n\x1a\n'
            or data[8:12] != struct.pack('>I', 13) or data[12:16] != b'IHDR'):
        raise ValueError('Not a PNG screenshot with a valid IHDR header')
    if zlib.crc32(data[12:29]) != struct.unpack('>I', data[29:33])[0]:
        raise ValueError('PNG header checksum mismatch')
    return struct.unpack('>II', data[16:24])


def inspect_frames(directory, manifest, pixels):
    records = list(attachment_records(manifest))
    result = []
    used_sources = set()
    root = directory.resolve()
    for frame in FRAMES:
        matches = [r for r in records if r['suggestedHumanReadableName'].startswith(frame + '_')
                   or r['suggestedHumanReadableName'] == frame]
        if len(matches) != 1:
            raise ValueError(f'Require one actual attachment for {frame}; found {len(matches)}')
        source = (directory / matches[0]['exportedFileName']).resolve()
        if not source.is_relative_to(root):
            raise ValueError('Attachment escapes exported directory')
        if not source.is_file() or source in used_sources:
            raise ValueError('Each capture frame must reference a distinct regular file')
        used_sources.add(source)
        data = source.read_bytes()
        width, height = png_dimensions(data)
        if (width, height) != tuple(pixels):
            raise ValueError(f'{frame}: actual {width}x{height}, require native {pixels}; no resizing')
        result.append(dict(frame=frame, source=source.relative_to(root).as_posix(), width=width, height=height,
                           sha256=hashlib.sha256(data).hexdigest()))
    return result


def package_frames(output, attachments, frames, source_commit, selection, profile):
    if output.exists():
        raise FileExistsError(output)
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='.capture-stage-', dir=output.parent) as temp:
        staging = pathlib.Path(temp) / 'packet'
        staging.mkdir()
        audit = write_packet(staging, attachments, frames, source_commit, selection, profile)
        if output.exists():
            raise FileExistsError(output)
        staging.rename(output)
    return audit


def write_packet(staging, attachments, frames, source_commit, selection, profile):
    for frame in frames:
        source = attachments / frame['source']
        original = staging / (frame['frame'] + '.png')
        data = source.read_bytes()
        if hashlib.sha256(data).hexdigest() != frame['sha256']:
            raise ValueError('Capture attachment changed after its inspection')
        original.write_bytes(data)
        candidate = staging / (frame['frame'] + '.jpg')
        # JPEG has no alpha channel. Keep original pixels/PNG and never resize.
        subprocess.run(['sips', '-s', 'format', 'jpeg', str(original), '--out', str(candidate)], check=True)
        dimensions = subprocess.check_output(['sips', '-g', 'pixelWidth', '-g', 'pixelHeight', str(candidate)], text=True)
        actual = tuple(int(re.search(key + r': (\d+)', dimensions)[1]) for key in ['pixelWidth', 'pixelHeight'])
        if actual != PROFILES[profile]['pixels']:
            raise ValueError('JPEG conversion changed native dimensions')
        frame['candidate'] = candidate.name
        frame['candidate_sha256'] = hashlib.sha256(candidate.read_bytes()).hexdigest()
    audit = dict(status='simulator-candidate-not-approved', source_commit=source_commit,
                 selection=selection, locale='en_US', orientation='portrait', frames=frames,
                 limits='Not physical-device/VoiceOver approval, signing, upload validation or submission')
    (staging / 'capture-audit.json').write_text(json.dumps(audit, indent=2) + '\n')
    return audit


def verify_packet(packet, expected_commit, profile):
    audit = json.loads((packet / 'capture-audit.json').read_text())
    if audit.get('status') != 'simulator-candidate-not-approved':
        raise ValueError('Unexpected capture evidence status')
    if audit.get('source_commit') != expected_commit:
        raise ValueError('Packet is for a different source commit')
    config = PROFILES[profile]
    selection = audit.get('selection', {})
    if selection.get('profile') != profile or selection.get('device') not in config['names']:
        raise ValueError('Packet has the wrong simulator class')
    frames = audit.get('frames', [])
    if [record.get('frame') for record in frames] != FRAMES:
        raise ValueError('Packet must list all six frames in order')
    for record in frames:
        frame = record['frame']
        original = (packet / (frame + '.png')).read_bytes()
        if png_dimensions(original) != config['pixels'] or (record.get('width'), record.get('height')) != config['pixels']:
            raise ValueError(f'{frame}: native dimensions do not match')
        if record.get('candidate') != frame + '.jpg':
            raise ValueError(f'{frame}: unexpected JPEG filename')
        candidate = (packet / (frame + '.jpg')).read_bytes()
        if not candidate.startswith(b'\xff\xd8') or not candidate.endswith(b'\xff\xd9'):
            raise ValueError(f'{frame}: invalid JPEG envelope')
        for data, key in [(original, 'sha256'), (candidate, 'candidate_sha256')]:
            if hashlib.sha256(data).hexdigest() != record.get(key):
                raise ValueError(f'{frame}: hash mismatch')
    return audit


def require_package_options(parser, args):
    missing = [name for name in ('attachments', 'output', 'commit', 'selection') if not getattr(args, name)]
    if missing:
        parser.error('package requires ' + ', '.join('--' + name for name in missing))
    if not re.fullmatch(r'[0-9a-f]{40}', args.commit):
        parser.error('package requires a real 40-character source commit')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['select', 'package', 'verify'])
    parser.add_argument('--profile', choices=PROFILES, required=True)
    parser.add_argument('--devices', type=pathlib.Path)
    parser.add_argument('--github-env', type=pathlib.Path)
    parser.add_argument('--selection', type=pathlib.Path)
    parser.add_argument('--attachments', type=pathlib.Path)
    parser.add_argument('--output', type=pathlib.Path)
    parser.add_argument('--commit')
    args = parser.parse_args()
    if args.action == 'select':
        if not args.devices or not args.github_env or not args.selection:
            parser.error('select requires --devices, --github-env and --selection')
        version, name, identifier, runtime = choose_device(json.loads(args.devices.read_text())['devices'], args.profile)
        selected = dict(profile=args.profile, device=name, udid=identifier, runtime=runtime)
        args.selection.write_text(json.dumps(selected, indent=2) + '\n')
        with args.github_env.open('a') as out:
            out.write('CAPTURE_SIMULATOR_ID=' + identifier + '\n')
        print(json.dumps(selected))
        return
    if args.action == 'verify':
        if not args.output or not args.commit or not re.fullmatch(r'[0-9a-f]{40}', args.commit):
            parser.error('verify requires --output and an exact 40-character --commit')
        try:
            verify_packet(args.output, args.commit, args.profile)
        except (OSError, TypeError, ValueError) as error:
            parser.exit(1, f'Capture verification failed: {error}\n')
        print('Capture packet matches the supplied commit, simulator class and recorded file hashes.')
        return
    require_package_options(parser, args)
    selection = json.loads(args.selection.read_text())
    if selection['profile'] != args.profile or selection['device'] not in PROFILES[args.profile]['names']:
        raise ValueError('Device selection does not match requested profile')
    frames = inspect_frames(args.attachments, json.loads((args.attachments / 'manifest.json').read_text()), PROFILES[args.profile]['pixels'])
    audit = package_frames(args.output, args.attachments, frames, args.commit, selection, args.profile)
    print(json.dumps(audit, indent=2))


if __name__ == '__main__':
    main()
