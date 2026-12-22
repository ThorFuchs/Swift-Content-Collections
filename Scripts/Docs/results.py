#!/usr/bin/env python3
"""Runs the examples of the documented checkout and records what they print.

    python3 Scripts/Docs/results.py --source DIR --out DIR --work DIR

Every result on the documentation site comes from here. SOURCE is the documented
checkout: its library, its CLI, its example programs and its lockfiles. The two
quick starts and the recorder of the book catalog's states come from this
checkout (Documentation/Site) and are compiled against SOURCE.

A program that fails, or whose output differs from the reference file that
SOURCE itself keeps, stops the build. OUT receives the raw outputs, which the
site publishes unchanged, and results.json for Scripts/Docs/site.py.
"""
import argparse
import http.client
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import time

TOOLING = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
LOCKED = '--force-resolved-versions'

# Shown on the site and run as shown. One new post names an author that does not exist.
BREAK = """cp -R Examples/Blog/content broken
printf -- '---\\ntitle: Lost author\\ndate: 2026-12-03\\nauthor: cy\\n---\\n' > broken/posts/lost.md"""


class ResultError(Exception):
    pass


def read(path, mode='r'):
    with open(path, mode, **({} if 'b' in mode else {'encoding': 'utf-8'})) as f:
        return f.read()


def pins(path):
    return {p['identity']: p['state'].get('revision') for p in json.loads(read(path))['pins']}


class Results:
    def __init__(self, source, out, work):
        self.source, self.out, self.work = (os.path.abspath(p) for p in (source, out, work))
        self.commands = {}
        os.makedirs(self.out, exist_ok=True)
        os.makedirs(self.work, exist_ok=True)

    def path(self, *parts):
        return os.path.join(self.out, *parts)

    def swift(self, label, arguments, cwd=None):
        """Runs `swift ...`; returns its standard output as bytes."""
        started = time.time()
        result = subprocess.run(['swift', *arguments], cwd=cwd or self.source, capture_output=True)
        if result.returncode:
            sys.stderr.write((result.stdout + result.stderr).decode(errors='replace'))
            raise ResultError(f'{label} failed with status {result.returncode}')
        print(f'   {label} ({time.time() - started:.0f} s)', flush=True)
        return result.stdout

    def example(self, package, product):
        return self.swift(f'{package} {product}', ['run', LOCKED, '--package-path', f'Examples/{package}', product])

    def save(self, name, data, reference=None):
        """Keeps an output; `reference` is the file of the source it must equal byte for byte."""
        if reference and data != read(os.path.join(self.source, reference), 'rb'):
            raise ResultError(f'{name} differs from {reference}')
        os.makedirs(os.path.dirname(self.path(name)), exist_ok=True)
        with open(self.path(name), 'wb') as f:
            f.write(data)

    def scratch(self, package, lockfile):
        """Copies a package of this checkout and points it at the documented source."""
        target = os.path.join(self.work, package.replace('/', '-'))
        shutil.copytree(os.path.join(TOOLING, 'Documentation/Site', package), target,
                        ignore=shutil.ignore_patterns('.build', 'Package.resolved'))
        manifest = os.path.join(target, 'Package.swift')
        text, count = re.subn(r'path: "[./]+"', lambda _: f'path: {json.dumps(self.source)}', read(manifest))
        if count != 1:
            raise ResultError(f'{package}: expected one package path')
        with open(manifest, 'w', encoding='utf-8') as f:
            f.write(text)
        shutil.copy2(os.path.join(self.source, lockfile), os.path.join(target, 'Package.resolved'))
        return target

    def check_pins(self, package, lockfile):
        """The scratch package resolved the revisions that the source locks."""
        locked = pins(os.path.join(self.source, lockfile))
        for identity, revision in pins(os.path.join(package, 'Package.resolved')).items():
            if locked.get(identity) != revision:
                raise ResultError(f'{os.path.basename(package)} resolved another {identity} than {lockfile}')

    # -- The parts ------------------------------------------------------------
    def quick_starts(self):
        for name, lockfile in (('App', 'Examples/CoreOnly/Package.resolved'), ('Web', 'Examples/Basics/Package.resolved')):
            package = self.scratch(f'QuickStart/{name}', lockfile)
            self.save(f'quickstart-{name.lower()}.txt', self.swift(f'quick start {name}', ['run', 'QuickStart'], package))
            self.check_pins(package, lockfile)
            if name == 'App' and {'swift-liquid', 'swift-argument-parser'} & set(pins(os.path.join(package, 'Package.resolved'))):
                raise ResultError('the quick start without Liquid resolved a gated dependency')

    def catalog(self):
        self.save('catalog.txt', self.example('CoreOnly', 'Catalog'), 'Examples/CoreOnly/expected-catalog.txt')
        lockfile = 'Examples/CoreOnly/Package.resolved'
        package = self.scratch('CatalogStates', lockfile)
        shutil.copytree(os.path.join(self.source, 'Examples/CoreOnly/Sources/BookCatalog'),
                        os.path.join(package, 'Sources/BookCatalog'))
        self.swift('catalog states', ['run', 'CatalogStates', self.path('catalog-states.json'), self.path('catalog')], package)
        self.check_pins(package, lockfile)
        check_catalog(json.loads(read(self.path('catalog-states.json'))), read(self.path('catalog.txt')))

    def basics(self):
        self.save('tab-separated.txt', self.example('Basics', 'TabSeparated'))
        self.save('source-revisions.txt', self.example('Basics', 'SourceRevisions'))

    def blog(self):
        self.save('blog.txt', self.example('Blog', 'Blog'))
        self.save('articles.html', self.example('Blog', 'MaterializedArticles'), 'Examples/Blog/expected-materialized.html')

    def website(self):
        """The same bytes from the static render and from the running Vapor server."""
        reference = 'Examples/Blog/expected-materialized.html'
        static = self.swift('Website static', ['run', LOCKED, '--package-path', 'Examples/Website', 'Website', '--render-static'])
        self.save('website-static.html', static, reference)
        folder = self.swift('Website binary', ['build', LOCKED, '--package-path', 'Examples/Website', '--show-bin-path'])
        with socket.socket() as probe:
            probe.bind(('127.0.0.1', 0))
            port = probe.getsockname()[1]
        server = subprocess.Popen([os.path.join(folder.decode().strip(), 'Website'), 'serve', '--hostname', '127.0.0.1',
                                   '--port', str(port)], cwd=self.source, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            status, kind, body = fetch(server, port, '/articles')
        finally:
            server.terminate()
            server.wait(timeout=30)
        if status != 200:
            raise ResultError(f'GET /articles answered {status}')
        self.save('website-route.html', body, reference)
        self.commands['route'] = {'status': status, 'contentType': kind, 'bytes': len(body), 'identical': body == static}

    def database(self):
        """Since 1.1. An older source has no such examples, and its page no such section."""
        if not os.path.isdir(os.path.join(self.source, 'Examples/SQLite')):
            return
        self.save('database-catalog.txt', self.example('SQLite', 'DatabaseCatalog'), 'Examples/SQLite/expected-database-catalog.txt')
        self.save('incomplete-pages.txt', self.example('Basics', 'IncompletePages'), 'Examples/Basics/expected-incomplete-pages.txt')

    def cli(self):
        self.swift('swift-content', ['build', LOCKED, '--product', 'swift-content'])
        folder = self.swift('CLI path', ['build', LOCKED, '--show-bin-path']).decode().strip()
        binary = os.path.join(folder, 'swift-content')
        scratch = os.path.join(self.work, 'cli')
        shutil.copytree(os.path.join(self.source, 'Examples/Blog/content'), os.path.join(scratch, 'Examples/Blog/content'))
        for command in BREAK.splitlines():
            subprocess.run(command, shell=True, check=True, cwd=scratch)
        runs = [
            ('version', '--version', 0),
            ('help-check', 'check --help', 0),
            ('help-export', 'export --help', 0),
            ('check', 'check --root Examples/Blog/content', 0),
            ('export', 'export --root Examples/Blog/content --view publishedArticles --pretty', 0),
            ('broken', 'check --root broken', 1),
            ('broken-json', 'check --root broken --format json', 1),
            ('broken-export', 'export --root broken --output site.json', 1),
        ]
        for name, arguments, expected in runs:
            result = subprocess.run([binary, *arguments.split()], cwd=scratch, capture_output=True, text=True,
                                    env={**os.environ, 'NO_COLOR': '1'})
            if result.returncode != expected:
                raise ResultError(f'swift-content {arguments}: status {result.returncode}, expected {expected}\n{result.stderr}')
            self.commands[name] = {'command': f'swift run swift-content {arguments}', 'status': result.returncode,
                                   'stdout': result.stdout, 'stderr': result.stderr}
        if os.path.exists(os.path.join(scratch, 'site.json')):
            raise ResultError('a failed export wrote its output file')
        self.save('published-articles.json', self.commands['export']['stdout'].encode())

    def run(self):
        for part in (self.cli, self.catalog, self.quick_starts, self.basics, self.blog, self.website, self.database):
            part()
        with open(self.path('results.json'), 'w', encoding='utf-8') as f:
            json.dump({'break': BREAK, 'commands': self.commands}, f, indent=2, ensure_ascii=False)
            f.write('\n')


def fetch(server, port, path):
    for _ in range(60):
        if server.poll() is not None:
            raise ResultError('the Website server stopped')
        try:
            connection = http.client.HTTPConnection('127.0.0.1', port, timeout=10)
            connection.request('GET', path)
            response = connection.getresponse()
            return response.status, response.getheader('Content-Type'), response.read()
        except ConnectionRefusedError:
            time.sleep(1)
    raise ResultError('the Website server did not answer')


def check_catalog(states, printed):
    """The recorded states say what the example program itself printed."""
    def page(label, p):
        return ''.join(f'{line}\n' for line in
                       [f'{label}: {p["title"]}, {len(p["authors"])} authors', *(f'  {b}' for b in p['books']), f'  {p["lookup"]}'])
    if len(states) != 3 or [s['published'] for s in states] != [True, False, True]:
        raise ResultError('the catalog no longer has a valid, a rejected and a recovered revision')
    one, two, three = states
    expected = (page('revision 1', one['current']) + 'revision 2 rejected:\n'
                + ''.join(f'  {d["description"]}\n' for d in two['diagnostics'])
                + 'current generation unchanged after the failed reload: true\n'
                + page('revision 3', three['current']) + page('revision 1, still readable', three['held']))
    if expected != printed:
        raise ResultError('the recorded catalog states differ from the output of Examples/CoreOnly Catalog')
    if not two['currentIsHeld'] or two['current'] != one['current'] or three['held'] != one['current']:
        raise ResultError('the first generation changed')
    if three['current']['generation'] == one['current']['generation']:
        raise ResultError('revision 3 did not publish a new generation')


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    parser.add_argument('--source', required=True, help='the documented checkout')
    parser.add_argument('--out', required=True)
    parser.add_argument('--work', required=True, help='empty scratch directory for the compiled packages')
    args = parser.parse_args(argv)
    try:
        Results(args.source, args.out, args.work).run()
    except ResultError as error:
        print(f'error: {error}', file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
