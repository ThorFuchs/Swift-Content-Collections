#!/usr/bin/env python3
"""Checks a built documentation site before it is kept or published.

    python3 Scripts/Docs/check-site.py SITE --source DIR [--work DIR]
        [--expect-version V] [--expect-sha SHA] [--report FILE]

  structure  the landing page, 404 page, build-info.json and all six modules
             exist, and each archive is built for /<prefix>/<Module>/
  links      every href and src of every page resolves inside the site and below
             the prefix; every #fragment of the landing page exists; links into
             the repository name the documented commit
  docc       every local reference in the DocC data resolves in its archive, and
             declarations link to the documented commit
  version    the landing page, every DocC page and build-info.json name one
             version and commit
  results    outputs with a reference file in the source are identical to it
  leaks      no build path, private repository name or credential

Exit status 1 lists every problem. Parts adapted from Scripts/Docs/check-site.py
of Swift Math Engine (Apache-2.0).
"""
import argparse
import glob
import html.parser
import json
import os
import re
import sys
import urllib.parse

MODULES = ['ContentCollections', 'ContentCollectionsMarkdown', 'ContentCollectionsYAML',
           'ContentCollectionsTOML', 'ContentCollectionsCSV', 'ContentCollectionsLiquid']
REFERENCES = {
    'results/catalog.txt': 'Examples/CoreOnly/expected-catalog.txt',
    'results/articles.html': 'Examples/Blog/expected-materialized.html',
    'results/website-static.html': 'Examples/Blog/expected-materialized.html',
    'results/website-route.html': 'Examples/Blog/expected-materialized.html',
}
# Only if the documented source has the reference file (since 1.1).
OPTIONAL_REFERENCES = {
    'results/database-catalog.txt': 'Examples/SQLite/expected-database-catalog.txt',
    'results/incomplete-pages.txt': 'Examples/Basics/expected-incomplete-pages.txt',
}
LEAKS = re.compile(r'/Users/|/home/[a-z]|/root/|/__w/|/tmp/|file://|localhost:'
                   r'|gh[pousr]_[A-Za-z0-9]{30}|github_pat_|PRIVATE KEY')


class Page(html.parser.HTMLParser):
    def __init__(self, text):
        super().__init__(convert_charrefs=True)
        self.urls, self.ids, self.repeated = [], set(), []
        self.feed(text)

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if attrs.get('id'):
            if attrs['id'] in self.ids:
                self.repeated.append(attrs['id'])
            self.ids.add(attrs['id'])
        self.urls += [attrs[name] for name in ('href', 'src') if attrs.get(name)]


def read(path):
    with open(path, encoding='utf-8', errors='replace') as f:
        return f.read()


class Checker:
    def __init__(self, args):
        self.args, self.site = args, os.path.abspath(args.site)
        self.problems, self.counts = [], {}
        self.info = json.loads(read(os.path.join(self.site, 'build-info.json')))
        self.prefix, self.commit = self.info['pathPrefix'], self.info['commit']
        self.repo = f'https://github.com/{self.info["repository"]}'
        self.landing = read(os.path.join(self.site, 'index.html'))
        self.ids = Page(self.landing).ids

    def expect(self, condition, area, message):
        self.counts[area] = self.counts.get(area, 0) + 1
        if not condition:
            self.problems.append(f'[{area}] {message}')

    def file(self, path):
        """The file that a path below the prefix serves, or None."""
        full = os.path.normpath(os.path.join(self.site, urllib.parse.unquote(path).lstrip('/')))
        if full != self.site and not full.startswith(self.site + os.sep):
            return None
        full = os.path.join(full, 'index.html') if os.path.isdir(full) else full
        return full if os.path.isfile(full) else None

    def structure(self):
        self.expect(self.file('404.html'), 'structure', '404.html is missing')
        self.expect(sorted(self.info['modules']) == sorted(MODULES), 'structure', f'modules are {sorted(self.info["modules"])}')
        for name, route in self.info['modules'].items():
            for path in (route, f'{name}/index.html', f'{name}/data/documentation/{name.lower()}.json', f'{name}/index/index.json'):
                self.expect(self.file(path), 'structure', f'{path} is missing')
            page = self.file(route)
            self.expect(page and f'var baseUrl = "{self.prefix}{name}/"' in read(page), 'structure', f'{name} is built for another path')

    def links(self):
        for path in sorted(glob.glob(os.path.join(self.site, '**', '*.html'), recursive=True)):
            relative = os.path.relpath(path, self.site)
            page = Page(read(path))
            self.expect(not page.repeated, 'links', f'{relative}: repeated ids {page.repeated}')
            for url in page.urls:
                problem = self.link_problem(relative, page, url)
                self.expect(not problem, 'links', f'{relative}: {url} {problem}')

    def link_problem(self, relative, page, url):
        parts = urllib.parse.urlsplit(url)
        if parts.scheme == 'https':
            inside = re.match(re.escape(self.repo) + r'/(?:blob|tree)/([^/]+)', url)
            return 'names another commit' if inside and inside.group(1) != self.commit else None
        if parts.scheme or parts.netloc:
            return 'is not an https link'
        if not parts.path:
            return None if parts.fragment in page.ids else 'has no target on the page'
        if parts.path.startswith('/'):
            if not parts.path.startswith(self.prefix):
                return f'leaves {self.prefix}'
            path = parts.path[len(self.prefix):]
        else:
            path = os.path.join(os.path.dirname(relative), parts.path)
        target = self.file(path)
        if not target:
            return 'does not resolve'
        if parts.fragment and target == os.path.join(self.site, 'index.html') and parts.fragment not in self.ids:
            return 'has no target on the landing page'
        return None

    def docc(self):
        for name in self.info['modules']:
            root, declarations = os.path.join(self.site, name), 0
            for path in glob.glob(os.path.join(root, 'data', '**', '*.json'), recursive=True):
                data = json.loads(read(path))
                for reference in (data.get('references') or {}).values():
                    urls = [reference.get('url'), *(v.get('url') for v in reference.get('variants') or [])]
                    for url in urls:
                        if isinstance(url, str) and url.startswith('/'):
                            local = urllib.parse.unquote(urllib.parse.urlsplit(url).path)
                            found = os.path.isfile(root + local) or os.path.isfile(os.path.join(root + local, 'index.html'))
                            self.expect(found, 'docc', f'{os.path.relpath(path, self.site)}: {url} does not resolve')
                remote = (data.get('metadata', {}).get('remoteSource') or {}).get('url')
                if remote:
                    declarations += 1
                    self.expect(remote.startswith(f'{self.repo}/blob/{self.commit}/Sources/'), 'docc', f'{remote} is another source')
            self.expect(declarations, 'docc', f'{name}: no declaration links to its source')

    def version(self):
        version, preview = self.info['version'], self.info['mode'] == 'preview'
        self.expect(preview or self.info['mode'] == 'release', 'version', f'unknown mode {self.info["mode"]}')
        self.expect(preview or (self.info['tag'] or '').removeprefix('v') == version, 'version', f'tag {self.info["tag"]} is not {version}')
        self.expect(self.args.expect_version in (None, version), 'version', f'{version} is not {self.args.expect_version}')
        self.expect(self.args.expect_sha in (None, self.commit), 'version', f'{self.commit} is not {self.args.expect_sha}')
        for name, value in (('version', version), ('commit', self.commit)):
            self.expect(f'<meta name="swift-content-docs:{name}" content="{value}">' in self.landing, 'version', f'the landing page names another {name}')
        self.expect(('class="preview-banner"' in self.landing) == preview, 'version', 'the preview banner is wrong')
        label = f'<span>Documentation for {version}' + (f' (preview of revision {self.commit[:7]})' if preview else '') + '</span>'
        for name in self.info['modules']:
            for path in glob.glob(os.path.join(self.site, name, 'documentation', '**', 'index.html'), recursive=True):
                self.expect(label in read(path), 'version', f'{os.path.relpath(path, self.site)}: the header names another version')

    def results(self):
        optional = {o: r for o, r in OPTIONAL_REFERENCES.items() if os.path.isfile(os.path.join(self.args.source, r))}
        for output, reference in {**REFERENCES, **optional}.items():
            with open(os.path.join(self.site, output), 'rb') as a, open(os.path.join(self.args.source, reference), 'rb') as b:
                self.expect(a.read() == b.read(), 'results', f'{output} differs from {reference}')
        for revision in (1, 2, 3):
            self.expect(f'id="revision-{revision}"' in self.landing, 'results', f'revision {revision} is not on the page')

    def leaks(self):
        paths = [os.path.abspath(p) for p in (self.args.source, self.args.work) if p]
        for path in glob.glob(os.path.join(self.site, '**', '*'), recursive=True):
            if not path.endswith(('.html', '.json', '.css', '.js', '.svg', '.txt')):
                continue
            # DocC's own compiled scripts are the same for every package.
            if re.search(r'/ContentCollections\w*/(js|css)/', path):
                continue
            text = read(path)
            found = LEAKS.search(text)
            leak = found.group(0) if found else next((p for p in paths if p in text), None)
            self.expect(not leak, 'leaks', f'{os.path.relpath(path, self.site)} contains {leak}')

    def run(self):
        for part in (self.structure, self.links, self.docc, self.version, self.results, self.leaks):
            part()
        return self.problems


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    parser.add_argument('site')
    parser.add_argument('--source', required=True, help='the documented checkout')
    parser.add_argument('--work', help='the build directory, whose path must not appear')
    parser.add_argument('--expect-version')
    parser.add_argument('--expect-sha')
    parser.add_argument('--report', help='append the summary as Markdown to this file')
    args = parser.parse_args(argv)
    checker = Checker(args)
    problems = checker.run()
    lines = [f'Site for {checker.info["version"]} ({checker.info["mode"]}) at {checker.commit[:7]}, served below {checker.prefix}', '',
             '| Check | Count |', '| --- | --- |', *(f'| {k} | {v:,} |' for k, v in checker.counts.items()), '',
             *([f'{len(problems)} problems:', *(f'- {p}' for p in problems[:200])] if problems else ['No problems.'])]
    print('\n'.join(lines))
    if args.report:
        with open(args.report, 'a', encoding='utf-8') as f:
            f.write('\n'.join(lines) + '\n')
    return 1 if problems else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
