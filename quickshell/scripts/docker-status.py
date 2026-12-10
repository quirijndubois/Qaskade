#!/usr/bin/env python3
# Prints JSON with every Docker container grouped by compose project:
# {"available": bool, "stacks": [{"name", "dir", "containers": [...]}]}.
# Containers outside compose land in a stack with an empty name.
# With --stats, prints the CPU % and memory bytes of every running container
# instead: {"<id>": {"cpu", "mem"}}. docker stats samples for ~2 s, so the
# singleton runs it separately to keep the container list fast.
import json, re, subprocess, sys

UNITS = {'b': 1, 'kb': 1e3, 'mb': 1e6, 'gb': 1e9, 'tb': 1e12,
         'kib': 1024, 'mib': 1024**2, 'gib': 1024**3, 'tib': 1024**4}


def to_bytes(s):
    m = re.match(r'([\d.]+)\s*([A-Za-z]+)', s.strip())
    return int(float(m.group(1)) * UNITS.get(m.group(2).lower(), 1)) if m else 0


if '--stats' in sys.argv:
    try:
        p = subprocess.run(['docker', 'stats', '--no-stream', '--no-trunc', '--format', 'json'],
                           capture_output=True, text=True, timeout=15)
    except (FileNotFoundError, subprocess.TimeoutExpired):
        p = None
    stats = {}
    for line in (p.stdout.splitlines() if p and p.returncode == 0 else []):
        try:
            c = json.loads(line)
            stats[c['ID'][:12]] = {
                'cpu': float(c.get('CPUPerc', '0').rstrip('%') or 0),
                'mem': to_bytes(c.get('MemUsage', '').split('/')[0]),
            }
        except (ValueError, KeyError):
            continue
    print(json.dumps(stats))
    raise SystemExit

try:
    p = subprocess.run(['docker', 'ps', '-a', '--no-trunc', '--format', 'json'],
                       capture_output=True, text=True, timeout=10)
except (FileNotFoundError, subprocess.TimeoutExpired):
    p = None
if p is None or p.returncode != 0:
    print(json.dumps({'available': False, 'stacks': []}))
    raise SystemExit

stacks = {}
for line in p.stdout.splitlines():
    try:
        c = json.loads(line)
    except ValueError:
        continue
    labels = {}
    for kv in c.get('Labels', '').split(','):
        k, _, v = kv.partition('=')
        labels[k] = v
    project = labels.get('com.docker.compose.project', '')
    s = stacks.setdefault(project, {
        'name': project,
        'dir': labels.get('com.docker.compose.project.working_dir', ''),
        'containers': [],
    })
    s['containers'].append({
        'id': c.get('ID', '')[:12],
        'name': c.get('Names', ''),
        'service': labels.get('com.docker.compose.service', ''),
        'image': c.get('Image', ''),
        'state': c.get('State', ''),
        'status': c.get('Status', ''),
        'health': c.get('HealthStatus', ''),
        'ports': c.get('Ports', ''),
    })

for s in stacks.values():
    s['containers'].sort(key=lambda c: (c['service'] or c['name']).lower())
# Named stacks alphabetically, loose containers last
out = sorted(stacks.values(), key=lambda s: (s['name'] == '', s['name'].lower()))
print(json.dumps({'available': True, 'stacks': out}))
