#!/usr/bin/env python3
"""Tests of the release decisions, the page template and the site checks. No Swift needed.

    python3 Scripts/Docs/test_docs_site.py
"""
import importlib.util
import json
import os
import tempfile
import unittest
from types import SimpleNamespace

HERE = os.path.dirname(os.path.abspath(__file__))


def load(name, file):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, file))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


resolve = load('resolve_release', 'resolve-release.py')
site = load('site_builder', 'site.py')
results = load('results', 'results.py')
check = load('check_site', 'check-site.py')


def release(tag, draft=False, prerelease=False):
    return {'tag_name': tag, 'draft': draft, 'prerelease': prerelease, 'published_at': '2026-12-21T20:20:58Z',
            'html_url': f'https://github.com/o/r/releases/tag/{tag}'}


RELEASES = [release('1.1.0-rc.1', prerelease=True), release('1.0.1'), release('1.0.0'), release('2.0.0', draft=True)]
SHAS = {'1.0.1': 'a' * 40, '1.0.0': 'b' * 40, '1.1.0': 'c' * 40}


class ReleaseDecisions(unittest.TestCase):
    def decide(self, name, event, ref='refs/tags/x', releases=RELEASES):
        return resolve.decide(name, event, ref, 'main', releases, SHAS.__getitem__)

    def rejected(self, reason, fatal, *arguments, **options):
        with self.assertRaisesRegex(resolve.Rejected, reason) as caught:
            self.decide(*arguments, **options)
        self.assertEqual(caught.exception.fatal, fatal)

    def test_the_newest_stable_release_is_published(self):
        plan = self.decide('release', {'action': 'published', 'release': release('1.0.1')})
        self.assertEqual((plan['deploy'], plan['mode'], plan['tag'], plan['sha']), (True, 'release', '1.0.1', 'a' * 40))

    def test_other_releases_build_nothing_and_do_not_fail(self):
        for reason, item in [('not the newest', release('1.0.0')), ('prerelease', release('1.1.0-rc.1', prerelease=True)),
                             ('draft', release('2.0.0', draft=True)), ('not a stable version', release('1.1.0-rc.1'))]:
            self.rejected(reason, False, 'release', {'action': 'published', 'release': item})
        self.rejected('not published', False, 'release', {'action': 'edited', 'release': release('1.0.1')})

    def test_a_manual_rebuild_runs_from_main_only(self):
        self.assertEqual(self.decide('workflow_dispatch', {}, ref='refs/heads/main')['tag'], '1.0.1')
        self.rejected('only from main', True, 'workflow_dispatch', {}, ref='refs/heads/topic')
        self.rejected('no stable release', True, 'workflow_dispatch', {}, ref='refs/heads/main', releases=[])

    def test_a_pull_request_is_a_preview(self):
        plan = self.decide('pull_request', {'pull_request': {'number': 7, 'head': {'sha': 'd' * 40}}})
        self.assertEqual((plan['deploy'], plan['mode'], plan['sha']), (False, 'preview', 'd' * 40))

    def test_versions_are_compared_as_numbers(self):
        self.assertEqual(resolve.latest_stable([release('1.0.10'), release('1.0.9')])['tag_name'], '1.0.10')

    def test_the_recheck_refuses_a_stale_build(self):
        resolve.recheck('1.0.1', 'a' * 40, RELEASES, SHAS.__getitem__)
        with self.assertRaisesRegex(resolve.Rejected, 'no longer the newest'):
            resolve.recheck('1.0.1', 'a' * 40, [*RELEASES, release('1.1.0')], SHAS.__getitem__)
        with self.assertRaisesRegex(resolve.Rejected, 'moved'):
            resolve.recheck('1.0.1', 'e' * 40, RELEASES, SHAS.__getitem__)


def page(generation, books):
    return {'generation': generation * 64, 'title': 'Library', 'lookup': 'b2: Two by Bo', 'authors': ['Ann', 'Bo'], 'books': books}


BOOK = '{"id":"b2","title":"Two","author":"bo","year":2019}'
LOST = '{"id":"b4","title":"<Four>","author":"cy","year":2020}'
BO = {'path': 'authors/bo.json', 'text': '{"slug":"bo","name":"Bo"}'}
FIRST = page('1', ['2019 Two (Bo)'])
STATES = [
    {'revision': 1, 'published': True, 'diagnostics': [], 'current': FIRST, 'held': FIRST, 'currentIsHeld': True,
     'files': [BO, {'path': 'books.json', 'text': f'[{BOOK}]'}]},
    {'revision': 2, 'published': False, 'current': FIRST, 'held': FIRST, 'currentIsHeld': True,
     'files': [BO, {'path': 'books.json', 'text': f'[{BOOK}, {LOST}]'}],
     'diagnostics': [{'code': 'danglingReference', 'message': "no entry with ID 'cy'", 'description': 'books.json:1: dangling',
                      'collection': 'books', 'file': 'books.json', 'line': 1, 'index': 1, 'pointer': '/author'}]},
    {'revision': 3, 'published': True, 'diagnostics': [], 'held': FIRST, 'currentIsHeld': False,
     'current': page('3', ['2019 Two (Bo)', '2020 <Four> (Cy)']),
     'files': [BO, {'path': 'authors/cy.json', 'text': '{"slug":"cy","name":"Cy"}'},
               {'path': 'books.json', 'text': f'[{BOOK}, {LOST}]'}]},
]
PRINTED = '''revision 1: Library, 2 authors
  2019 Two (Bo)
  b2: Two by Bo
revision 2 rejected:
  books.json:1: dangling
current generation unchanged after the failed reload: true
revision 3: Library, 2 authors
  2019 Two (Bo)
  2020 <Four> (Cy)
  b2: Two by Bo
revision 1, still readable: Library, 2 authors
  2019 Two (Bo)
  b2: Two by Bo
'''


class Catalog(unittest.TestCase):
    def test_only_the_reported_value_is_marked(self):
        text = site.catalog_state(STATES[1], STATES[0])
        self.assertIn('<mark class="wrong">&quot;author&quot;:&quot;cy&quot;</mark>', text)
        self.assertEqual(text.count('<li class="wrong">'), 1)
        self.assertNotIn('<mark class="wrong">&quot;author&quot;:&quot;bo&quot;</mark>', text)
        self.assertIn('danglingReference', text)
        self.assertNotIn('<b>&lt;Four&gt;</b>', text)

    def test_a_recovered_revision_shows_the_new_and_the_held_generation(self):
        text = site.catalog_state(STATES[2], STATES[1])
        self.assertIn('generation ' + '3' * 12, text)
        self.assertIn('Held since revision 1', text)
        self.assertIn('<b>&lt;Four&gt;</b> <span class="added">new</span>', text)
        self.assertIn('authors/cy.json <mark class="new">new file</mark>', text)

    def test_recorded_states_must_match_the_printed_output(self):
        results.check_catalog(STATES, PRINTED)
        with self.assertRaisesRegex(results.ResultError, 'differ from the output'):
            results.check_catalog(STATES, PRINTED.replace('2020', '2021'))
        changed = json.loads(json.dumps(STATES))
        changed[2]['held']['generation'] = '9' * 64
        with self.assertRaisesRegex(results.ResultError, 'first generation changed'):
            results.check_catalog(changed, PRINTED)


class Template(unittest.TestCase):
    def test_blocks_nesting_and_inserted_braces(self):
        values = {'a': '1', 'liquid': '{{ note.title }}'}
        text = site.render('<!-- if:preview -->\nP\n<!-- endif:preview -->\n{{x|{{a}}|}} {{liquid}}', {'release'},
                           lambda key: values.get(key) or key)
        self.assertEqual(text, 'x|1| {{ note.title }}')
        with self.assertRaisesRegex(site.SiteError, 'unbalanced'):
            site.render('<!-- if:preview -->', set(), str)

    def test_an_excerpt_needs_both_ends(self):
        self.assertEqual(site.excerpt('a\nb\nc\nd', 'b', 'd', 'x'), 'b\nc')
        with self.assertRaisesRegex(site.SiteError, 'no lines'):
            site.excerpt('a\nb', 'b', 'z', 'x')


class Checks(unittest.TestCase):
    def checker(self, files, commit='a' * 40):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        info = {'repository': 'o/r', 'pathPrefix': '/r/', 'commit': commit, 'version': '1.0.0', 'mode': 'preview', 'modules': {}}
        for name, text in {'index.html': '<p id="top">', 'build-info.json': json.dumps(info), **files}.items():
            path = os.path.join(folder.name, name)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, 'w', encoding='utf-8') as f:
                f.write(text)
        return check.Checker(SimpleNamespace(site=folder.name, source=folder.name + '-source', work=None))

    def test_links(self):
        links = ['ok.html', '/r/ok.html', '/r/#top', '#here', 'https://github.com/o/r/blob/' + 'a' * 40 + '/x', 'https://github.com/o/r/issues']
        bad = ['gone.html', '/ok.html', '/r/#gone', '#gone', 'http://example.org/', '../../x', 'https://github.com/o/r/blob/main/x']
        page = '<p id="here">' + ''.join(f'<a href="{u}">x</a>' for u in links + bad)
        checker = self.checker({'ok.html': page})
        checker.links()
        self.assertEqual(len(checker.problems), len(bad), checker.problems)
        for url in bad:
            self.assertTrue(any(f' {url} ' in p for p in checker.problems), url)

    def test_leaks(self):
        checker = self.checker({'a.html': 'see /home/runner/work', 'b.json': '"/tmp/x"', 'c.html': 'at https://example.org/home'})
        checker.leaks()
        self.assertEqual(len(checker.problems), 2, checker.problems)


if __name__ == '__main__':
    unittest.main()
