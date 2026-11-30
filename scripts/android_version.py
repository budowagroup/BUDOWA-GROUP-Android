"""Allocate the date-based Android version for one production workflow run."""
import json
import os
import time
from datetime import datetime, time as midnight, timedelta, timezone
from urllib.parse import urlencode
from urllib.request import Request, urlopen
from zoneinfo import ZoneInfo

WARSAW = ZoneInfo('Europe/Warsaw')
BRANCH = 'release/production'
# Run 84 was the final production APK using the old numbering scheme.
LAST_LEGACY_RUN = 84

def local_date(stamp):
    return datetime.fromisoformat(stamp.replace('Z', '+00:00')).astimezone(WARSAW).date()

def local_day_bounds(stamp):
    day = local_date(stamp)
    start = datetime.combine(day, midnight.min, WARSAW).astimezone(timezone.utc)
    end = datetime.combine(day + timedelta(days=1), midnight.min, WARSAW).astimezone(timezone.utc) - timedelta(seconds=1)
    return tuple(x.strftime('%Y-%m-%dT%H:%M:%SZ') for x in (start, end))

def calendar_version(current, history):
    number = int(current['run_number'])
    if current['head_branch'] != BRANCH or number <= LAST_LEGACY_RUN:
        raise ValueError('Not a calendar-numbered production run')
    day = local_date(current['created_at'])
    numbers = {
        int(row['run_number']) for row in history
        if row['head_branch'] == BRANCH
        and LAST_LEGACY_RUN < int(row['run_number']) <= number
        and local_date(row['created_at']) == day
    }
    if number not in numbers:
        raise ValueError('Current run not yet in workflow history')
    # Global run_number is increasing independently of the user-facing date.
    version_code = 1000 + number
    if not 19 < version_code <= 2_100_000_000:
        raise ValueError('Invalid Android versionCode')
    return f'{day:%y.%m.%d}.{len(numbers)}', version_code

def main():
    base = os.environ['GITHUB_API_URL'].rstrip('/') + '/repos/' + os.environ['GITHUB_REPOSITORY']
    token = os.environ['GH_TOKEN']
    def get(path, params=None):
        url = base + path
        if params:
            url += '?' + urlencode(params)
        req = Request(url, headers={
            'Authorization': 'Bearer ' + token,
            'Accept': 'application/vnd.github+json',
            'X-GitHub-Api-Version': '2022-11-28',
        })
        with urlopen(req, timeout=30) as response:
            return json.load(response)
    current = get('/actions/runs/' + os.environ['GITHUB_RUN_ID'])
    start, end = local_day_bounds(current['created_at'])
    for attempt in range(4):
        rows = []
        for page in range(1, 11):
            result = get('/actions/runs', {
                'branch': BRANCH, 'created': start + '..' + end,
                'per_page': 100, 'page': page,
            })
            batch = result['workflow_runs']
            if result['total_count'] > 1000:
                raise ValueError('Daily workflow history exceeded API search limit')
            rows.extend(row for row in batch if row['workflow_id'] == current['workflow_id'])
            if len(batch) < 100:
                break
        try:
            name, code = calendar_version(current, rows)
            break
        except ValueError:
            if attempt == 3:
                raise
            time.sleep(3)
    with open(os.environ['GITHUB_OUTPUT'], 'a', encoding='utf-8') as output:
        output.write(f'version_name={name}\nversion_code={code}\n')
    print(f'Android version: {name} (versionCode {code})')

if __name__ == '__main__':
    main()
