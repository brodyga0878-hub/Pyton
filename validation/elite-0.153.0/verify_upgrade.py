"""Verify the cold 0.152.0 to 0.153.0 save upgrade in two compiled game packages.

Requires Godot 4.6.3 and Python 3.11+ on Linux. Only accept the two published
APK hashes before starting Godot. This does not install the application.
"""
import argparse
import hashlib
import json
import os
import re
import subprocess
import struct
from pathlib import Path, PurePosixPath
from zipfile import ZipFile


HERE = Path(__file__).resolve().parent
OLD_SHA256 = '63ff985d923073d6c291da61952710e2c7ea310956d909de08fcf7529b7d33f0'
NEW_SHA256 = '12ce5bce14ad0bfa719b5fd09082734be5b4f36d3313584fa9912b72e6f6ddd3'
PROBE = 'checks/upgrade_compat.gd'
SELECTED = {'flight.json', 'old-colonies.json', 'old-solar.json'} | {
    f'old-{layout}-{stage}.{suffix}' for layout in ('legacy', 'current')
    for stage in ('rim', 'transit') for suffix in ('json', 'zip')}
SELECTED |= {'old-solar.zip'} | {
    f'old-{location}.{suffix}' for location in ('lave', 'gateway', 'core', 'bridge', 'trade', 'gate', 'london', 'courier', 'warehouses', 'sol-supply') for suffix in ('json', 'zip')}


def sha256(path):
    with path.open('rb') as handle:
        return hashlib.file_digest(handle, 'sha256').hexdigest()


def overlay(source, dest):
    with ZipFile(source) as incoming, ZipFile(dest, 'w') as result:
        if incoming.testzip() is not None:
            raise ValueError(f'Corrupt package: {source}')
        paths = set()
        for item in incoming.infolist():
            name = item.filename
            if not name.startswith('assets/') or name.startswith('assets/dexopt/'):
                continue
            name = name.removeprefix('assets/')
            if item.is_dir() or name == PROBE:
                continue
            path = PurePosixPath(name)
            if path.is_absolute() or '..' in path.parts or name in paths:
                raise ValueError(f'Invalid asset path: {name}')
            paths.add(name)
            result.writestr(name, incoming.read(item))
        if 'project.binary' not in paths or 'scripts/flight_sim.gdc' not in paths:
            raise ValueError('Package must contain the exported project and its compiled flight simulation')
        result.write(HERE / 'upgrade_compat.gd', PROBE)
    return len(paths)


def compare_graph(old, new):
    # Compare both mapped components of the two signed archives directly.
    # This runs independently of the position, course and fare checks in Godot.
    summary = {}
    with ZipFile(old) as prior, ZipFile(new) as candidate:
        for name, key in [('sector_index.bin', 'galaxy_index'), ('links.bin', 'galaxy_links')]:
            path = 'assets/data/galaxy/' + name
            data = prior.read(path)
            if data != candidate.read(path):
                raise ValueError(f'The candidate changed {name} relative to the old APK')
            summary[key] = {'sha256': hashlib.sha256(data).hexdigest(), 'bytes': len(data)}
            if key == 'galaxy_links':
                signature, count = struct.unpack_from('<4sI', data)
                if signature != b'EL01' or count != 337738 or len(data) != 8 + count * 8:
                    raise ValueError('Unexpected galactic graph format or count')
                summary['galaxy_link_pairs'] = count // 2
    return summary


def checkpoint_files(case):
    return {path.relative_to(case / 'data').as_posix(): sha256(path)
            for path in sorted((case / 'data').rglob('*'))
            if path.is_file() and (path.name in SELECTED or path.suffix == '.voyage')}


def run(case, phase, package, schema):
    stage = case / phase
    stage.mkdir()
    asset_pack = stage / 'apk-assets.zip'
    count = overlay(package, asset_pack)
    env = os.environ | {f'XDG_{item.upper()}_HOME': str(case / item) for item in ('data', 'cache', 'config')}
    env['GODOT_SILENCE_ROOT_WARNING'] = '1'
    command = ['godot', '--headless', '--path', str(stage), '--main-pack', str(asset_pack),
               '--script', f'res://{PROBE}', '--', f'--{phase}', str(schema)]
    process = subprocess.run(command, env=env, text=True, capture_output=True, timeout=1050)
    output = process.stdout + process.stderr
    log = case / f'upgrade-{phase}.log'
    log.write_text(output)
    print(output, end='')
    summary = re.search(r'^Save compatibility ([\d.]+): (\d+) checks, (\d+) failures$', output, re.MULTILINE)
    if not summary or process.returncode or int(summary.group(3)) or re.search(r'^\s*(SCRIPT ERROR:|ERROR:)', output, re.MULTILINE):
        raise SystemExit(f'Save compatibility {phase} stage failed. See {log}')
    return {'version': summary.group(1), 'schema': schema, 'assertions': int(summary.group(2)), 'failures': int(summary.group(3)),
            'asset_entries': count, 'package_sha256': sha256(package), 'package_kind': package.suffix.removeprefix('.')}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('old_apk', type=Path)
    parser.add_argument('new_apk', type=Path)
    parser.add_argument('output', type=Path, help='A new directory outside the game project')
    args = parser.parse_args()
    for path, digest in ((args.old_apk, OLD_SHA256), (args.new_apk, NEW_SHA256)):
        if path.suffix != '.apk' or sha256(path) != digest:
            parser.error(f'Expected the published APK, got {path} (SHA-256 mismatch)')
    graph = compare_graph(args.old_apk, args.new_apk)
    case = args.output.resolve()
    case.mkdir(parents=True)
    old = run(case, 'old', args.old_apk, 90)
    if old['version'] != '0.152.0':
        raise ValueError('Wrong source package version')
    checked = checkpoint_files(case)
    if len(checked) != 34 or not SELECTED <= {Path(name).name for name in checked}:
        raise SystemExit(f'Expected 34 prior-build save artifacts, found {list(checked)}')
    controls, = (case / 'data').rglob('reference.json')
    control_digest = sha256(controls)
    (case / 'checkpoint.json').write_text(json.dumps(checked, ensure_ascii=False, indent=2) + '\n')
    result = run(case, 'new', args.new_apk, 91)
    if result['version'] != '0.153.0':
        raise ValueError('Wrong candidate package version')
    if checkpoint_files(case) != checked or sha256(controls) != control_digest:
        raise SystemExit('Cold restore unexpectedly modified a prior-version save artifact')
    report = {'status': 'verified', 'source_apk_sha256': old['package_sha256'],
              'old_checks': old['assertions'], 'new_checks': result['assertions'],
              'old': old, 'new': result, 'verified_old_files': len(checked), 'graph': graph,
              'cases': ['home_route', 'near_id_coordinate_fingerprint', 'galaxy_index_and_links_byte_identical', 'explicit_legacy_and_indexed_layouts',
                        'eight_atlas_layout_controls_at_positive_x_and_negative_y_20_and_21',
                        'ordinary_radio_scan_and_stellar_observation', 'preplanned_eight_ly_route',
                        'old_named_library_slot', 'restoration_from_old_and_new_diagnostic_archives',
                        'paid_jump_from_json_and_zip', 'arrival_without_double_charge', 'five_existing_ports',
                        'no_retroactive_payments', 'one_hour_economy_after_migration', 'sol_earth_identity',
                        'individual_voyage_modes', 'historical_addresses_119', 'local_targets_2157',
                        'cold_sol_lave_gateway_and_quena_json_zip', 'unchanged_old_target_positions',
                        'paid_deep_bridge_json_zip', 'bridge_arrival_without_double_charge',
                        'lave_rations_purchase_and_planned_jump', 'lave_departure_clearance',
                        'diso_arrival_and_sale', 'london_surface_courier', 'delivery_in_progress',
                        'payment_and_reload_after_migration', 'old_dos_33_goods_by_330_ports',
                        'four_hour_supply_migration_without_backfill', 'supply_checkpoint_reloaded',
                        'live_sol_freight_json_zip', 'preserve_routes_and_escrow_with_active_orders',
                        'new_piracy_state_and_no_replayed_shipments', 'sol_supply_next_shift_vs_previous_package']}
    for phase, prefix, key in [('old', 'Original measurements', 'original'), ('new', 'Settlements after 1h', 'continued'),
                               ('new', 'Historical targets', 'historical'),
                               ('new', 'Migrated voyages', 'voyages'),
                               ('new', 'Supply migration', 'supply'),
                               ('new', 'Active Sol supply', 'sol_supply')]:
        measurements = re.search(r'^' + prefix + r' (\{.*\})$', (case / f'upgrade-{phase}.log').read_text(), re.M)
        if not measurements:
            raise SystemExit(f'Missing {phase} observation summary')
        report[key] = json.loads(measurements.group(1))
    (case / 'summary.json').write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n')
    print('Old saves and diagnostic ZIP retained without rewriting.')


if __name__ == '__main__':
    main()
