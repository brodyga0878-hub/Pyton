"""Verify the cold 0.147.0 to 0.148.0 save upgrade in two compiled game packages.

Requires Godot 4.6.3 and Python 3.11+ on Linux. Only accept the two published
APK hashes before starting Godot. This does not install the application.
"""
import argparse
import hashlib
import json
import os
import re
import subprocess
from pathlib import Path, PurePosixPath
from zipfile import ZipFile


HERE = Path(__file__).resolve().parent
OLD_SHA256 = '230166c2e57635f0b56044784d807f24b80c311c373d7d67040e64445436012d'
NEW_SHA256 = 'd8c22399cfc9d9f56b541a05cbe7f1a6fc2c3e806914f7a0e22aefbaf6e83bb2'
PROBE = 'checks/upgrade_compat.gd'
SELECTED = {'old-solar.json', 'old-solar-diagnostics.zip', 'old-circuit-freight.json', 'old-power-freight.json', 'old-paid-trades.json', 'flight.json',
            'old-commander.json', 'old-passengers.json', 'old-active-player-tender.json', 'old-active-player-tender.zip', 'old-deposit.json',
            'old-idle.json', 'old-queue.json', 'old-stellar-scoop.json', 'old-giant.json', 'old-colony.json'}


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
    case = args.output.resolve()
    case.mkdir(parents=True)
    old = run(case, 'old', args.old_apk, 87)
    checked = checkpoint_files(case)
    if len(checked) != 17 or not SELECTED <= {Path(name).name for name in checked}:
        raise SystemExit(f'Expected seventeen prior-build save artifacts, found {list(checked)}')
    (case / 'checkpoint.json').write_text(json.dumps(checked, ensure_ascii=False, indent=2) + '\n')
    result = run(case, 'new', args.new_apk, 88)
    if checkpoint_files(case) != checked:
        raise SystemExit('Cold restore unexpectedly modified a prior-version save artifact')
    report = {'status': 'verified', 'source_apk_sha256': old['package_sha256'],
              'old_checks': old['assertions'], 'new_checks': result['assertions'],
              'old': old, 'new': result, 'verified_old_files': len(checked),
              'cases': ['solar_landing_and_observation', 'named_voyage', 'diagnostics_zip', 'hired_named_crew',
                        'market_cargo_and_bank_loan', 'active_npc_procurement_and_treasury_settlement',
                        'schema87_booked_circuit_and_power_shipments_settle_once_in_the_register',
                        'paid_treasury_customs_and_original_receipts_survive',
                        'synthetic_commander_import_pilot_balance_hull_and_cargo',
                        'existing_paid_pilot_tender_and_active_cargo_and_reservation_survive_and_settle_once',
                        'active_tender_diagnostics_metadata_and_report_import',
                        'active_passengers_preserve_legacy_25_percent_advance_and_no_open_deposit',
                        'maturing_time_deposit_is_claimed_only_once',
                        'idle_industry_and_two_commissioned_colonies_survive',
                        'day_old_factory_restart_without_player_injection_or_retroactive_earnings',
                        'inbound_docking_queue_retains_permit_and_autopilot_captures',
                        'stationary_stellar_scoop_does_not_restart_or_issue_partial_hydrogen',
                        'orbital_mode_and_giant_trajectory_are_preserved',
                        'ongoing_faction_construction_and_paid_supplies_resume']}
    progress = re.search(r'^Idle industry upgrade (\{.*\})$', (case / 'upgrade-new.log').read_text(), re.M)
    if not progress:
        raise SystemExit('Missing post-upgrade industry results')
    report['idle_industry'] = json.loads(progress.group(1))
    (case / 'summary.json').write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n')
    print('Old saves and diagnostic ZIP retained without rewriting.')


if __name__ == '__main__':
    main()
