import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import struct
import subprocess
import tempfile
from zipfile import ZipFile


ERRORS = re.compile(r'^\s*(SCRIPT ERROR:|ERROR:)', re.M)
RESULT = re.compile(r'(?:(\d+) checks, )?(\d+) failures\.?\s*$', re.M)


def digest(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def build_overlay(apk_path, source, output):
    pack = output / 'apk-assets.zip'
    with ZipFile(apk_path) as apk, ZipFile(pack, 'w') as bundle:
        assert apk.testzip() is None
        assets = [name for name in apk.namelist() if name.startswith('assets/') and not name.endswith('/') and not name.startswith('assets/dexopt/')]
        assert len(assets) == len(set(assets)) and 'assets/project.binary' in assets
        assert not any(name.startswith('assets/tests/') for name in assets)
        modules = [name for name in assets if name.endswith('.gdc')]
        cockpit = {p.relative_to(source).as_posix(): {'bytes': p.stat().st_size, 'sha256': digest(p)}
                   for p in sorted((source / 'data/cockpit').glob('*.bin'))}
        packed = {k.removeprefix('assets/') for k in assets if k.startswith('assets/data/cockpit/') and k.endswith('.bin')}
        if not cockpit or set(cockpit) != packed or any(asset['bytes'] < 1 for asset in cockpit.values()):
            raise ValueError(f'Cockpit resource mismatch. Source: {sorted(cockpit)}. APK: {sorted(packed)}')
        for name in assets:
            data = apk.read(name)
            relative = name.removeprefix('assets/')
            assert not PurePosixPath(relative).is_absolute() and '..' not in PurePosixPath(relative).parts
            if name in modules:
                assert data[:4] == b'GDSC', name
            if relative.startswith('data/'):
                assert data == (source / relative).read_bytes(), relative
            bundle.writestr(relative, data)
        fixtures = [path for path in (source / 'tests' / 'fixtures').rglob('*') if path.is_file()]
        for path in sorted([*(source / 'tests').glob('*.gd'), *fixtures]):
            bundle.write(path, path.relative_to(source).as_posix())
        alignment = {}
        for name in apk.namelist():
            if not name.startswith('lib/') or not name.endswith('.so'):
                continue
            data = apk.read(name)
            assert name.split('/')[1] == 'arm64-v8a' and data[:5] == b'\x7fELF\2' and struct.unpack_from('<H', data, 18)[0] == 183
            start, = struct.unpack_from('<Q', data, 32)
            size, count = struct.unpack_from('<HH', data, 54)
            headers = [struct.unpack_from('<IIQQQQQQ', data, start + size * i) for i in range(count)]
            segments = [header for header in headers if header[0] == 1]
            assert segments and all(header[7] >= 16384 and header[2] % header[7] == header[3] % header[7] for header in segments)
            alignment[name] = min(header[7] for header in segments)
        assert alignment and modules
    with ZipFile(apk_path) as apk, ZipFile(pack) as bundle:
        assert bundle.testzip() is None
        assert all(apk.read(name) == bundle.read(name.removeprefix('assets/')) for name in assets)
    return pack, {'packaged_assets': len(assets), 'compiled_scripts': len(modules), 'native_alignment': alignment,
                  'apk_sha256': digest(apk_path), 'cockpit_assets': cockpit}


def run_script(output, argv, name, timeout):
    suffix = [f'res://tests/{name}.gd'] if name else ['--quit-after', '90']
    command = [*argv, '--script', *suffix] if name else [*argv, *suffix]
    path = output / (f'{name}.log' if name else 'startup.log')
    with tempfile.TemporaryDirectory(prefix='player-', dir=output) as temp:
        env = os.environ | {f'XDG_{key}_HOME': f'{temp}/{key.lower()}' for key in ('DATA', 'CONFIG', 'CACHE')}
        env['GODOT_SILENCE_ROOT_WARNING'] = '1'
        try:
            process = subprocess.run(command, capture_output=True, timeout=timeout, text=True, env=env)
            log = process.stdout + process.stderr
            code = process.returncode
        except subprocess.TimeoutExpired as error:
            def decoded(value):
                return (value or b'').decode('utf-8', 'replace')
            log = decoded(error.stdout) + decoded(error.stderr) + f'\nERROR: Timeout after {timeout} seconds\n'
            code = 124
    path.write_text(log)
    matches = RESULT.findall(log) if name else []
    if code or ERRORS.search(log) or (name and (len(matches) != 1 or int(matches[0][1]))):
        print('FAILED', name or 'startup', code, matches, flush=True)
        return name, -1
    return name, int(matches[0][0]) if name and matches[0][0] else None


def main():
    parser = argparse.ArgumentParser(description='Verify an exact Elite source tree or Godot resources extracted byte-for-byte from a signed APK.')
    parser.add_argument('source', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('--apk', type=Path)
    parser.add_argument('--prepare', action='store_true')
    parser.add_argument('--tests', nargs='+')
    parser.add_argument('--jobs', type=int, default=4)
    parser.add_argument('--timeout', type=int, default=450)
    args = parser.parse_args()
    source, output = args.source.resolve(), args.output.resolve()
    expected = {path.stem for path in (source / 'tests').glob('test_*.gd')}
    suites = sorted(set(args.tests)) if args.tests else sorted(expected)
    # Give the cockpit and active input paths quick feedback on this version.
    # Run the longer multi-system, orbital and story scenarios early too.
    cockpit = ('test_dos_console', 'test_hd_console', 'test_flight_console', 'test_flight_hud', 'test_flight_buttons', 'test_dos_hud', 'test_cockpit',
               'test_touch', 'test_approach_hud', 'test_flight_camera', 'test_flight_comms',
               'test_thargoid_survey')
    first = ("test_orbit_planning", "test_npc_freight", "test_density_atlas", "test_sector_density", "test_sector_names", "test_settlement_support", "test_report", "test_faction_strategy_world", "test_orbits", "test_sector_voyage", "test_expanded_galaxy", "test_jumps", "test_body_orbits", "test_sector", "test_galactic_atlas", "test_reconnaissance", "test_galactic_routes")
    suites.sort(key=lambda t: -1 if t.startswith(cockpit) else 0 if t in first else 1 if t > 'test_passenger' else 2)
    if not expected or set(suites) - expected or args.jobs < 1:
        parser.error('No tests, unrecognized test names or invalid --jobs')
    if not (source / 'project.godot').is_file():
        parser.error('Source must point to an extracted Elite project')
    if not args.apk and not (source / '.godot' / 'imported').is_dir():
        parser.error('Import the source resources before testing')
    output.mkdir(parents=True, exist_ok=True)
    failures = []
    report = {}
    argv = ['godot', '--headless', '--path', str(source)]
    if args.apk:
        pack, report = build_overlay(args.apk, source, output)
        argv = ['godot', '--headless', '--path', str(output), '--main-pack', str(pack)]
    if not args.prepare:
        if args.apk:
            _, result = run_script(output, argv, '', args.timeout)
            report['startup_passed'] = result != -1
            if not report['startup_passed']:
                failures.append('startup')
        with ThreadPoolExecutor(max_workers=args.jobs) as executor:
            results = dict(executor.map(lambda name: run_script(output, argv, name, args.timeout), suites))
        failures.extend(sorted(name for name, count in results.items() if count == -1))
        report.update(suites=results, failures=failures, assertions=sum(n for n in results.values() if n is not None and n >= 0))
    (output / 'summary.json').write_text(json.dumps(report, indent=2) + '\n')
    print(json.dumps({key: len(value) if key == 'suites' else value for key, value in report.items()}))
    return int(bool(failures))


if __name__ == '__main__':
    raise SystemExit(main())
