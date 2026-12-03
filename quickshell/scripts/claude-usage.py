#!/usr/bin/env python3
# Prints Claude subscription usage limits as JSON for the ClaudeUsage singleton:
# {"source": "api"|"statusline"|"", "updated": epoch, "plan": str,
#  "limits": [{"id", "label", "pct", "resets_at"}]}.
# Asks the usage endpoint Claude Code itself uses, with Claude Code's OAuth token
# (never refreshed here, so it can't race Claude Code's own login), at most once
# per 5 min (--force: 30 s). Between requests, or when one fails, it prints the
# last saved result. `--statusline` reads Claude Code's status line JSON from
# stdin and saves its rate_limits instead, which keeps the numbers current while
# the token is expired.
import datetime, json, os, sys, tempfile, time, urllib.request

HOME = os.path.expanduser('~')
CACHE = os.path.join(HOME, '.config/quickshell/claude-usage')
CREDENTIALS = os.path.join(HOME, '.claude/.credentials.json')
URL = 'https://api.anthropic.com/api/oauth/usage'
LABELS = {
    'five_hour': 'Session (5 h)',
    'seven_day': 'Week',
    'seven_day_opus': 'Week · Opus',
    'seven_day_sonnet': 'Week · Sonnet',
}


def load_cache():
    try:
        with open(CACHE) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {'source': '', 'updated': 0, 'fetched': 0, 'plan': '', 'limits': []}


def save_cache(data):
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(CACHE), prefix='.claude-usage-')
    with os.fdopen(fd, 'w') as f:
        json.dump(data, f)
    os.replace(tmp, CACHE)


def epoch(v):
    if isinstance(v, (int, float)):
        return int(v)
    if isinstance(v, str) and v:
        try:
            return int(datetime.datetime.fromisoformat(v.replace('Z', '+00:00')).timestamp())
        except ValueError:
            pass
    return 0


# Both the endpoint ({utilization, resets_at: ISO}) and the status line
# ({used_percentage, resets_at: epoch}) map to the same shape
def parse_limits(obj):
    limits = []
    for key, label in LABELS.items():
        w = obj.get(key)
        if not isinstance(w, dict):
            continue
        pct = w.get('utilization', w.get('used_percentage'))
        if pct is None:
            continue
        limits.append({'id': key, 'label': label, 'pct': float(pct), 'resets_at': epoch(w.get('resets_at'))})
    return limits


def fetch(cache):
    with open(CREDENTIALS) as f:
        oauth = json.load(f)['claudeAiOauth']
    cache['plan'] = oauth.get('subscriptionType') or cache.get('plan', '')
    if oauth.get('expiresAt', 0) / 1000 < time.time():
        return False
    req = urllib.request.Request(URL, headers={
        'Authorization': 'Bearer ' + oauth['accessToken'],
        'anthropic-beta': 'oauth-2025-04-20',
        'User-Agent': 'qaskade-bar',
    })
    with urllib.request.urlopen(req, timeout=10) as r:
        limits = parse_limits(json.load(r))
    if not limits:
        return False
    cache.update(source='api', updated=int(time.time()), limits=limits)
    return True


def main():
    cache = load_cache()

    if '--statusline' in sys.argv:
        try:
            limits = parse_limits(json.load(sys.stdin).get('rate_limits') or {})
        except (ValueError, AttributeError):
            return
        if limits:
            cache.update(source='statusline', updated=int(time.time()), limits=limits)
            save_cache(cache)
        return

    interval = 30 if '--force' in sys.argv else 300
    if time.time() - cache.get('fetched', 0) >= interval:
        cache['fetched'] = int(time.time())
        try:
            fetch(cache)
        except Exception:
            pass
        save_cache(cache)

    # A window whose reset has passed starts over at 0
    now = time.time()
    for w in cache['limits']:
        if w['resets_at'] and w['resets_at'] < now:
            w['pct'], w['resets_at'] = 0.0, 0
    cache.pop('fetched', None)
    print(json.dumps(cache))


main()
