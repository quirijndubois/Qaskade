#!/usr/bin/env python3
# Prints a JSON list with the git state of every repo directly under ~/dev:
# branch, changed/untracked files and commits ahead of / behind upstream.
# With --fetch, fetches each repo first so "behind" reflects the remote.
import json, os, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.expanduser('~/dev')
FETCH = '--fetch' in sys.argv
ENV = dict(os.environ,
           GIT_TERMINAL_PROMPT='0',
           GIT_SSH_COMMAND='ssh -o BatchMode=yes -o ConnectTimeout=5',
           LC_ALL='C')


def git(path, *args, timeout=15):
    return subprocess.run(['git', '-C', path, *args], capture_output=True,
                          text=True, env=ENV, timeout=timeout)


def repo_state(name):
    path = os.path.join(ROOT, name)
    r = {'name': name, 'path': path, 'branch': '', 'upstream': False,
         'ahead': 0, 'behind': 0, 'changed': 0, 'untracked': 0, 'error': ''}
    try:
        if FETCH:
            f = git(path, 'fetch', '--quiet', '--prune', timeout=30)
            if f.returncode != 0:
                r['error'] = 'fetch failed'
        s = git(path, 'status', '--porcelain=v2', '--branch')
        if s.returncode != 0:
            r['error'] = 'status failed'
            return r
        for line in s.stdout.splitlines():
            if line.startswith('# branch.head '):
                r['branch'] = line[14:]
            elif line.startswith('# branch.upstream '):
                r['upstream'] = True
            elif line.startswith('# branch.ab '):
                a, b = line[12:].split()
                r['ahead'], r['behind'] = int(a), -int(b)
            elif line.startswith('?'):
                r['untracked'] += 1
            elif line[:1] in ('1', '2', 'u'):
                r['changed'] += 1
        if r['branch'] == '(detached)':
            h = git(path, 'rev-parse', '--short', 'HEAD')
            r['branch'] = 'detached @ ' + h.stdout.strip()
    except subprocess.TimeoutExpired:
        r['error'] = 'timed out'
    return r


names = sorted((n for n in os.listdir(ROOT)
                if os.path.exists(os.path.join(ROOT, n, '.git'))), key=str.lower)
with ThreadPoolExecutor(max_workers=8) as pool:
    print(json.dumps(list(pool.map(repo_state, names))))
