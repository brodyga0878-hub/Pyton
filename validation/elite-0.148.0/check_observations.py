"""Cross-check Elite 0.148.0 measurements and the 0.147.0 baseline. Python 3.11+."""
import argparse
import json
import math
from pathlib import Path

HERE = Path(__file__).resolve().parent
DAY = 86400


def check_economy(rows):
    baseline = json.loads((HERE.parent / 'elite-0.147.0' / 'evidence.json').read_text(encoding='utf-8'))['background']
    old = {int(r['epoch']): r for r in baseline}
    current = {r['seconds']: r for r in rows}
    assert len(rows) == len(current) == 43 and old.keys() <= current.keys()
    assert [r['seconds'] for r in rows[-30:]] == [day * DAY for day in range(1, 31)]
    assert all(r['restored'] and r['player'] == 0 and r['bytes'] > 0 for r in rows)
    # Both runs are identical until the first hourly shift.
    for epoch, row in old.items():
        if epoch <= 3600:
            assert current[epoch]['produced'] == row['produced']
    assert old[DAY * 30]['colonies'] == 2 and old[DAY * 30]['produced'] == 64
    for before, after in zip(rows, rows[1:]):
        assert after['seconds'] > before['seconds']
        for field in ('mined', 'receipts', 'haulage', 'energy', 'exports', 'sales', 'consumption', 'produced'):
            assert after[field] >= before[field], (field, after['seconds'])
        assert after['receipts'] == after['haulage'] + after['energy'] + after['exports']
        assert after['consumption'] <= 6 * after['exports']
        assert after['sales'] + 6 * after['exports'] <= after['produced']
        assert after['mined'] <= 8 * (after['seconds'] // 3600)
        commissioned = {(r['owner'], port) for r in after['growth'] for port in r['ports']}
        projects = after['upgrades']
        assert len({p['port'] for p in projects}) == len(projects)
        assert all((p['owner'], p['port']) in commissioned and p['epoch'] <= after['seconds'] for p in projects)
    assert current[7050]['growth'][0]['reserve_spent'] == 289
    assert len(current[7200]['upgrades']) == 3
    for day in range(1, 31):
        r = current[day * DAY]
        assert r['mined'] == day * 192 and r['produced'] == 56 + day * 192
    end = rows[-1]
    assert (end['receipts'], end['haulage'], end['energy'], end['exports']) == (2176, 727, 720, 729)
    assert (end['consumption'], end['sales']) == (4374, 1440)
    print(f"Economy: {len(rows)} restores, {end['produced']} circuits, {end['receipts']} settlements")


def check_flight(observations):
    fleet = {h['id']: h for h in observations['hulls']}
    assert len(fleet) == len(observations['hulls']) == 45
    for ship in fleet.values():
        assert ship['autopilot_ok'] and ship['minimum_in_motion'] >= 0
        assert ship['centred'] >= ship['gear'] and ship['centred'] >= ship['offset']
        for offset, key in [(0, 'centred'), (2.1, 'offset')]:
            radius = math.hypot(ship['beam'] / 2 + offset, ship['height'] / 2)
            assert abs(4.4 - radius - ship[key]) < 0.00001
    assert sum(ship['offset'] >= 0 for ship in fleet.values()) == 28
    assert fleet['lumen']['offset'] > 0 > fleet['breakwater']['offset']
    moon = observations['moon']
    entered, exited = moon['observed']
    assert (entered['body'], exited['body']) == (1541800557, 1541800556)
    assert 0 <= entered['second'] - moon['predicted'] < 0.1
    assert entered['second'] < exited['second'] < 30 and 0 <= moon['error'] < 0.02
    hot, cool = observations['heat']
    assert hot['initial_speed'] == cool['initial_speed'] and 6 <= hot['initial_speed'] <= 36
    assert not hot['shield'] and not hot['collecting'] and hot['peak'] >= 76
    assert cool['shield'] and cool['collecting'] and cool['peak'] < 55
    assert (hot['samples'][-1][0], hot['canisters']) == (2.15, 1)
    assert (cool['samples'][-1][0], cool['canisters']) == (5.0, 4)
    print(f"Flight: {len(fleet)} dockings, 2 gravity transitions, 2 scoop passes")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('observations', type=Path, nargs='?', default=HERE / 'observations.json')
    args = parser.parse_args()
    if not __debug__:
        parser.error('Run without -O so validation assertions are enabled')
    data = json.loads(args.observations.read_text(encoding='utf-8'))
    assert data['version'] == '0.148.0'
    check_economy(data['economy'])
    check_flight(data)


if __name__ == '__main__':
    main()
