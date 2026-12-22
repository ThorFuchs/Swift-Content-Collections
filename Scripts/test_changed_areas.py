#!/usr/bin/env python3
"""python3 Scripts/test_changed_areas.py"""
import importlib.util
import json
import os
import subprocess
import tempfile
import unittest
from unittest import mock

SPEC = importlib.util.spec_from_file_location('areas', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'changed-areas.py'))
areas = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(areas)


class ChangedAreas(unittest.TestCase):
    def test_documentation_alone_skips_the_apple_job(self):
        self.assertIsNone(areas.needs_apple(['Documentation/Site/index.html', 'Scripts/Docs/site.py', 'README.md',
                                             'Documentation/Site/QuickStart/App/Package.swift', '.github/workflows/docs-site.yml']))

    def test_code_inputs_and_unknown_paths_need_it(self):
        for path in ['Package.swift', 'Package.resolved', 'Sources/ContentCollections/FileSystem.swift',
                     'Sources/ContentCollections/ContentCollections.docc/GettingStarted.md', 'Tests/x.swift',
                     'Examples/Blog/content/posts/hello.md', '.github/workflows/ci.yml', 'Scripts/cross-platform.sh',
                     'Schemas/content.schema.json', 'New/README.md', 'Documentation', 'xREADME.md', 'README.md.swift']:
            self.assertEqual(areas.needs_apple([path]), path)

    def test_a_mixed_change_needs_it(self):
        self.assertEqual(areas.needs_apple(['README.md', 'Sources/a.swift']), 'Sources/a.swift')

    def test_an_unknown_or_empty_change_needs_it(self):
        self.assertTrue(areas.needs_apple(None))
        self.assertTrue(areas.needs_apple([]))

    def event(self, name, event):
        with tempfile.NamedTemporaryFile('w', suffix='.json') as f:
            json.dump(event, f)
            f.flush()
            with mock.patch.dict(os.environ, {'GITHUB_EVENT_NAME': name, 'GITHUB_EVENT_PATH': f.name}):
                return areas.files_of_event()

    def test_events(self):
        with tempfile.TemporaryDirectory() as folder:
            def git(*arguments):
                return subprocess.run(['git', '-c', 'user.name=t', '-c', 'user.email=t@example.invalid', '-c', 'commit.gpgsign=false',
                                       *arguments], cwd=folder, check=True, capture_output=True, text=True).stdout.strip()

            def commit():
                git('add', '-A')
                git('commit', '-qm', 'c')
                return git('rev-parse', 'HEAD')
            git('init', '-q')
            os.mkdir(os.path.join(folder, 'Sources'))
            with open(os.path.join(folder, 'Sources/a.swift'), 'w') as f:
                f.write('let a = 1\n' * 20)
            first = commit()
            os.mkdir(os.path.join(folder, 'Documentation'))
            os.rename(os.path.join(folder, 'Sources/a.swift'), os.path.join(folder, 'Documentation/a.swift'))
            second = commit()
            here = os.getcwd()
            os.chdir(folder)
            try:
                pull = {'pull_request': {'base': {'sha': first}, 'head': {'sha': second}}}
                self.assertEqual(areas.needs_apple(self.event('pull_request', pull)), 'Sources/a.swift')
                push = {'before': first, 'after': second}
                self.assertEqual(sorted(self.event('push', push)), ['Documentation/a.swift', 'Sources/a.swift'])
                self.assertIsNone(self.event('push', {**push, 'forced': True}))
                self.assertIsNone(self.event('push', {**push, 'before': '0' * 40}))
                self.assertIsNone(self.event('push', {**push, 'before': '1' * 40}))
                self.assertIsNone(self.event('workflow_dispatch', {}))
            finally:
                os.chdir(here)


if __name__ == '__main__':
    unittest.main()
