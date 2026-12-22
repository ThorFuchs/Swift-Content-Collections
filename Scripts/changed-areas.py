#!/usr/bin/env python3
"""Decides whether a change needs the macOS and iOS job of ci.yml.

The Apple runners are few. A change that touches only the documentation site or
other prose cannot change what that job checks, so it is skipped then. Only the
paths in EDITORIAL count as such. Any other path, a mixture, a deletion or a
rename that involves one, and a change that cannot be determined run the job.

In CI (GITHUB_EVENT_NAME, GITHUB_EVENT_PATH, GITHUB_OUTPUT set):
  pull_request  the files between the merge base and the head
  push          the files between the previous and the pushed commit
  anything else runs the job
Locally:  python3 Scripts/changed-areas.py --files PATH...

Adapted from Scripts/CI/changed-areas.py of Swift Math Engine (Apache-2.0).
"""
import json
import os
import re
import subprocess
import sys

# Matched against the whole path. Examples and test data can be Markdown, so there is no rule for "*.md".
EDITORIAL = re.compile(r'''
    Documentation/.+
  | Scripts/Docs/.+
  | Scripts/(changed-areas|test_changed_areas)\.py
  | \.github/workflows/docs-site\.yml
  | \.github/(ISSUE_TEMPLATE/.+|pull_request_template\.md)
  | (README|CHANGELOG|CONTRIBUTING|SECURITY|AGENTS|CLAUDE)\.md
  | LICENSE | NOTICE | \.spi\.yml
''', re.X)


def needs_apple(files):
    """The first file that needs the Apple job, or None. `None` as input means unknown."""
    if files is None:
        return '(changed files unknown)'
    if not files:
        return '(no changed files found)'
    return next((f for f in files if not EDITORIAL.fullmatch(f)), None)


def git_diff(commits):
    # --no-renames lists a renamed file under its old and its new path.
    result = subprocess.run(['git', 'diff', '--name-only', '--no-renames', '-z', commits], capture_output=True, text=True)
    if result.returncode:
        print(f'::warning::git diff {commits} failed: {result.stderr.strip()}')
        return None
    return [path for path in result.stdout.split('\0') if path]


def files_of_event():
    try:
        with open(os.environ['GITHUB_EVENT_PATH'], encoding='utf-8') as f:
            event = json.load(f)
        name = os.environ['GITHUB_EVENT_NAME']
        if name == 'pull_request':
            pull = event['pull_request']
            return git_diff(f'{pull["base"]["sha"]}...{pull["head"]["sha"]}')
        if name == 'push' and not event.get('forced') and event['before'].strip('0'):
            return git_diff(f'{event["before"]}..{event["after"]}')
    except (KeyError, OSError, ValueError) as error:
        print(f'::warning::cannot read the event: {error!r}')
    return None


def main(argv):
    reason = needs_apple(argv[1:] if argv[:1] == ['--files'] else files_of_event())
    print(f'apple={"true" if reason else "false"}  {reason or "only documentation changed"}')
    if os.environ.get('GITHUB_OUTPUT'):
        with open(os.environ['GITHUB_OUTPUT'], 'a', encoding='utf-8') as f:
            f.write(f'apple={"true" if reason else "false"}\n')


if __name__ == '__main__':
    main(sys.argv[1:])
