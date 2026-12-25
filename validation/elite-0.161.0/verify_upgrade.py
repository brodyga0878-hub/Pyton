"""Verify the cold 0.160.0 to 0.161.0 save upgrade in two compiled game packages.

Requires Godot 4.6.3 and Python 3.11+ on Linux. Only accept the two published
APK hashes and all six previous demo ZIPs before starting Godot. This does not install the application.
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
CONTACT_SHA256 = '75c0aa7c12d4de315340d8d53b9a3bd56e606bd49bacb0cad18320aa52fa34e8'
PHIANDZE_SHA256 = 'e951294056cd16f1b347c9e25837b5294ca65b56a4d8196a16f5d0884dce13e6'
NEW_SHA256 = 'f36566d6a3a2e1a136ae92d1b498151e643e80aa5c1239ba7890db5d34c6dfd4'
OLD_SHA256 = '3b46b5071819e3829b74e613d9af6fdf0e187fd30ba7327020f179356dcb8a1c'
EARTH_SHA256 = '5007391dc637db15cd36e1d61476507ba443e9e2b5e6f0786800bb8e907aa79d'
SCOUTS_SHA256 = '81e699238967b77666ea4af71e996185d9d8d58a909d190366680c96bdbf4d9e'
THARGOIDS_SHA256 = '2c3a7fd54c076e833383b21aa15755e5d2a632aa1f646714499fced4bde3e3bf'
RIEDQUAT_SHA256 = '23f8dfd38614e266e961df1204679cc0a4c8d942f58bfad8636c4f85e3bf23ac'
PROBE = 'checks/upgrade_compat.gd'
SELECTED = {'flight.json', 'old-colonies.json', 'old-solar.json'} | {
    f'old-{layout}-{stage}.{suffix}' for layout in ('legacy', 'current')
    for stage in ('rim', 'transit') for suffix in ('json', 'zip')}
SELECTED |= {'old-solar.zip'} | {
    f'old-{location}.{suffix}' for location in ('lave', 'gateway', 'core', 'bridge', 'trade', 'gate', 'london', 'courier', 'warehouses', 'sol-supply',
        'fleet', 'riedquat', 'riedquat-warning', 'calendar', 'thargoids', 'supplied', 'thargoids-long', 'contact', 'phiandze', 'midflight',
        'earth', 'scouts', 'pleione') for suffix in ('json', 'zip')}

SELECTED |= {f'old-hud-{mode}-{hand}.json' for mode in range(4) for hand in range(2)}
SELECTED |= {f'old-colony-{system}.{suffix}' for system in
             (419885686, 419885695, 419885691, 414463183, 414383184, 410729973) for suffix in ('json', 'zip')}


SELECTED |= {f'old-board-{system}.{suffix}' for system in
             (907287, 1024108, 979254, 964634, 935456, 878509, 878564, 864512, 864560) for suffix in ('json', 'zip')}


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
    parser.add_argument('--riedquat', type=Path, help='Published 0.153.0 Riedquat ZIP')
    parser.add_argument('--thargoids', type=Path, help='Published 0.154.0 Thargoids ZIP')
    parser.add_argument('--contact', type=Path, help='Published 0.155.0 Contact ZIP')
    parser.add_argument('--phiandze', type=Path, help='Published 0.155.0 Phiandze ZIP')
    parser.add_argument('--earth', type=Path, help='Published 0.156.0 Earth ZIP')
    parser.add_argument('--scouts', type=Path, help='Published 0.156.0 Scouts ZIP')
    args = parser.parse_args()
    pilots = []
    for arg, label, digest, version in [(args.contact, 'Contact', CONTACT_SHA256, '0.155.0'),
                                        (args.phiandze, 'Phiandze', PHIANDZE_SHA256, '0.155.0'),
                                        (args.earth, 'Earth', EARTH_SHA256, '0.156.0'),
                                        (args.scouts, 'Scouts', SCOUTS_SHA256, '0.156.0')]:
        path = arg or args.old_apk.resolve().parent.parent / f'elite-{version}' / f'Elite-{version}-{label}.zip'
        if not path.is_file() or sha256(path) != digest:
            parser.error(f'Expected the published {label} ZIP, got {path} (missing or SHA-256 mismatch)')
        os.environ['ELITE_' + label.upper()] = str(path.resolve())
        pilots.append((path, label.lower(), digest))
    thargoids = args.thargoids or args.old_apk.resolve().parent.parent / 'elite-0.154.0' / 'Elite-0.154.0-Thargoids.zip'
    if not thargoids.is_file() or sha256(thargoids) != THARGOIDS_SHA256:
        parser.error(f'Expected the published Thargoids ZIP, got {thargoids} (missing or SHA-256 mismatch)')
    os.environ['ELITE_THARGOIDS'] = str(thargoids.resolve())
    demo = args.riedquat or args.old_apk.resolve().parent.parent / 'elite-0.153.0' / 'Elite-0.153.0-Riedquat.zip'
    if not demo.is_file() or sha256(demo) != RIEDQUAT_SHA256:
        parser.error(f'Expected the published Thargoids and Riedquat ZIPs, got {demo} (missing or SHA-256 mismatch)')
    os.environ['ELITE_RIEDQUAT'] = str(demo.resolve())
    for path, digest in ((args.old_apk, OLD_SHA256), (args.new_apk, NEW_SHA256)):
        if path.suffix != '.apk' or sha256(path) != digest:
            parser.error(f'Expected the published APK, got {path} (SHA-256 mismatch)')
    graph = compare_graph(args.old_apk, args.new_apk)
    case = args.output.resolve()
    case.mkdir(parents=True)
    old = run(case, 'old', args.old_apk, 93)
    if old['version'] != '0.160.0':
        raise ValueError('Wrong source package version')
    checked = checkpoint_files(case)
    if len(checked) != 98 or not SELECTED <= {Path(name).name for name in checked}:
        raise SystemExit(f'Expected 98 prior-build save artifacts, found {list(checked)}')
    for published, label, digest in pilots + [(demo, 'riedquat', RIEDQUAT_SHA256), (thargoids, 'thargoids', THARGOIDS_SHA256)]:
        demo_copy, = (case / 'data').rglob(f'old-{label}.zip')
        if sha256(demo_copy) != digest:
            raise SystemExit(f'Mismatched copy of the published {label} pilot')
        with ZipFile(published) as prior:
            if prior.read('flight.json') != demo_copy.with_suffix('.json').read_bytes():
                raise SystemExit(f'Published {label} JSON differs from the original embedded pilot')
    controls, = (case / 'data').rglob('reference.json')
    control_digest = sha256(controls)
    (case / 'checkpoint.json').write_text(json.dumps(checked, ensure_ascii=False, indent=2) + '\n')
    result = run(case, 'new', args.new_apk, 94)
    if result['version'] != '0.161.0':
        raise ValueError('Wrong candidate package version')
    if checkpoint_files(case) != checked or sha256(controls) != control_digest:
        raise SystemExit('Cold restore unexpectedly modified a prior-version save artifact')
    report = {'status': 'verified', 'source_apk_sha256': old['package_sha256'],
              'old_checks': old['assertions'], 'new_checks': result['assertions'],
              'old': old, 'new': result, 'verified_old_files': len(checked), 'graph': graph,
              'earth_sha256': EARTH_SHA256, 'scouts_sha256': SCOUTS_SHA256,
              'contact_sha256': CONTACT_SHA256, 'phiandze_sha256': PHIANDZE_SHA256,
              'riedquat_sha256': RIEDQUAT_SHA256, 'thargoids_sha256': THARGOIDS_SHA256,
              'cases': ['home_route', 'near_id_coordinate_fingerprint', 'galaxy_index_and_links_byte_identical', 'explicit_legacy_and_indexed_layouts',
                        'eight_atlas_layout_controls_at_positive_x_and_negative_y_20_and_21',
                        'ordinary_radio_scan_and_stellar_observation', 'preplanned_eight_ly_route',
                        'old_named_library_slot', 'restoration_from_old_and_new_diagnostic_archives',
                        'paid_jump_from_json_and_zip', 'arrival_without_double_charge', 'five_existing_ports',
                        'no_retroactive_payments', 'one_hour_economy_after_migration', 'sol_earth_identity',
                        'individual_voyage_modes', 'historical_addresses_119', 'local_targets_2157',
                        'cold_sol_lave_gateway_and_quena_json_zip', 'legacy_coordinates_in_changed_barycentric_systems',
                        'paid_deep_bridge_json_zip', 'bridge_arrival_without_double_charge',
                        'lave_rations_purchase_and_planned_jump', 'lave_departure_clearance',
                        'diso_arrival_and_sale', 'london_surface_courier', 'delivery_in_progress',
                        'payment_and_reload_after_migration', 'old_dos_33_goods_by_330_ports',
                        'four_hour_supply_migration_without_backfill', 'supply_checkpoint_reloaded',
                        'live_sol_freight_json_zip', 'preserve_routes_and_escrow_with_active_orders',
                        'piracy_state_and_no_replayed_shipments', 'sol_supply_next_shift_vs_previous_package',
                        'live_interstellar_fleet_json_and_zip', 'regional_and_global_escrow',
                        'active_replacement_and_loot_ledger', 'five_shifts_identical_across_three_load_paths_with_new_prices_and_preserved_prior_invariants',
                        'published_riedquat_zip_and_json', 'riedquat_launch_and_pending_radio_demand',
                        'single_radio_response_and_fence_inventory', 'reexport_post_radio_report',
                        'nine_board_systems_json_zip', '150_appended_dos_sites', 'six_unopened_system_json_zip_pilots', 'six_retained_ports_outside_historical_range',
                        'two_days_of_active_diplomacy', 'first_two_shifts_match_previous_game',
                        'thargoids_published_zip_and_json', 'miackce_autodock_and_twelve_deliveries',
                        'forty_eight_hour_assisted_growth', 'intact_colony_ledger_and_live_deposits',
                        'first_contact_honours_a_prior_hive_delivery_once',
                        'published_contact_and_phiandze_zip_json', 'first_contact_midflight_autopilot_reengagement',
                        'same_miackce_landing_and_observation', 'phiandze_mediation_and_blockade_continuations',
                        'published_earth_and_scouts_zip_json', 'four_hud_modes_and_both_handedness_layouts',
                        'earth_to_abraham_lincoln_autodock', 'vehoeth_to_pleione_paid_jump_and_landing',
                        'surface_save_recovery_mining_and_liftoff']}
    for phase, prefix, key in [('old', 'Original measurements', 'original'), ('new', 'Settlements after 1h', 'continued'),
                               ('new', 'Historical targets', 'historical'),
                               ('new', 'Migrated voyages', 'voyages'),
                               ('new', 'Supply migration', 'supply'),
                               ('new', 'Active Sol supply', 'sol_supply'),
                               ('new', 'Interstellar fleet', 'fleet'),
                               ('new', 'Riedquat pilot', 'riedquat'),
                               ('new', 'Preserved port boundary', 'port_boundary'),
                               ('new', 'Thargoid pilot', 'thargoids'),
                               ('new', 'Embassy pilots', 'embassy'),
                               ('new', 'Cockpit pilots', 'cockpit'),
                               ('new', 'Calendar migration', 'calendar')]:
        measurements = re.search(r'^' + prefix + r' (\{.*\})$', (case / f'upgrade-{phase}.log').read_text(), re.M)
        if not measurements:
            raise SystemExit(f'Missing {phase} observation summary')
        report[key] = json.loads(measurements.group(1))
    (case / 'summary.json').write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n')
    print('Old saves and diagnostic ZIP retained without rewriting.')


if __name__ == '__main__':
    main()
