#!/usr/bin/env python3
# Prints JSON with every Docker container grouped by compose project:
# {"available": bool, "stacks": [{"name", "dir", "containers": [...]}]}.
# Containers outside compose land in a stack with an empty name.
import json, subprocess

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
