#!/usr/bin/env python3
# Prints JSON with the Proton VPN account and connection, read from the
# protonvpn CLI: {"installed", "account", "connected", "server", "location",
# "load", "protocol"}. --countries adds "countries": [{"name", "code"}]
# (signed in only).
# --servers XX instead prints {"country", "servers": [{"name", "city", "load",
# "score", "features", "tier", "online", "entry"}]} for one country, best
# score first, from the server list the CLI caches (loads included).
import json, os, shutil, subprocess, sys

if not shutil.which('protonvpn'):
    print(json.dumps({'installed': False}))
    raise SystemExit

if '--servers' in sys.argv:
    code = sys.argv[sys.argv.index('--servers') + 1].upper()
    servers = []
    try:
        with open(os.path.expanduser('~/.cache/Proton/VPN/serverlist.json')) as f:
            logicals = json.load(f).get('LogicalServers', [])
    except (OSError, ValueError):
        logicals = []
    names = {1: 'secure-core', 2: 'tor', 4: 'p2p', 8: 'streaming'}
    for s in logicals:
        if s.get('ExitCountry') != code:
            continue
        servers.append({
            'name': s['Name'], 'city': s.get('City') or '', 'load': s.get('Load', -1),
            'score': s.get('Score', 0), 'tier': s.get('Tier', 0),
            'features': [n for bit, n in names.items() if s.get('Features', 0) & bit],
            'online': bool(s.get('Status')), 'entry': s.get('EntryCountry', code),
        })
    servers.sort(key=lambda s: (not s['online'], s['score']))
    print(json.dumps({'country': code, 'servers': servers}))
    raise SystemExit


def start(*args):
    return subprocess.Popen(['protonvpn', *args], stdout=subprocess.PIPE,
                            stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL, text=True)


def output(p):
    try:
        return p.communicate(timeout=30)[0]
    except subprocess.TimeoutExpired:
        p.kill()
        return ''


# Each call takes about half a second, so run them side by side
info = start('info')
status = start('status')
countries = start('countries', 'list') if '--countries' in sys.argv else None

out = {'installed': True, 'account': '', 'connected': False,
       'server': '', 'location': '', 'load': -1, 'protocol': ''}

for line in output(info).splitlines():
    if line.startswith('Account:'):
        name = line.partition(':')[2].strip().strip("'")
        out['account'] = '' if name == 'None' else name

for line in output(status).splitlines():
    key, _, value = line.partition(':')
    value = value.strip()
    if key == 'Status':
        out['connected'] = value == 'Connected'
    elif key == 'Server':
        # "NL#123 in Amsterdam, Netherlands"
        out['server'], _, out['location'] = value.partition(' in ')
    elif key == 'Load':
        out['load'] = int(value.rstrip('%') or -1)
    elif key == 'Protocol':
        out['protocol'] = value

if countries:
    # Table with a "Country  Code" header and a dashed rule under it
    rows = []
    for line in output(countries).splitlines():
        name, _, code = line.rstrip().rpartition(' ')
        name = name.strip()
        if len(code) == 2 and code.isupper() and name and not name.startswith('-'):
            rows.append({'name': name, 'code': code})
    out['countries'] = rows

print(json.dumps(out))
