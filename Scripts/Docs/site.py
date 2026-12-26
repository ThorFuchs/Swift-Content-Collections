#!/usr/bin/env python3
"""Assembles the documentation site from DocC archives and recorded results.

    index.html, site.css, site.js   the landing page, from Documentation/Site
    <Module>/                       one DocC archive per library product
    results/                        what the examples printed, unchanged
    build-info.json                 version, tag, commit and module routes

Everything about the package (version, sources, results, DocC) comes from the
documented checkout; the page, its styles and the quick starts come from this
checkout. A placeholder that names a missing file, symbol or result stops the
build. Scripts/Docs/site.sh runs this script; see Documentation/Documentation-Site.md.

Parts adapted from Scripts/Docs/site.py of Swift Math Engine (Apache-2.0).
"""
import argparse
import datetime
import glob
import html
import json
import os
import re
import shutil
import sys
import textwrap

TOOLING = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
DESIGN = os.path.join(TOOLING, 'Documentation', 'Site')

BLOCK = re.compile(r'[ \t]*<!-- if:([a-z]+) -->\n?(.*?)[ \t]*<!-- endif:\1 -->\n?', re.S)
PLACEHOLDER = re.compile(r'\{\{((?:(?!\{\{|\}\}).)+)\}\}', re.S)
# Inserted text may itself contain "{{", for example a Liquid template.
OPEN = '\ue000'


class SiteError(Exception):
    pass


def read(path):
    with open(path, encoding='utf-8') as f:
        return f.read()


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w', encoding='utf-8') as f:
        f.write(text)


def esc(text):
    return html.escape(str(text), quote=True)


def render(text, flags, resolve):
    """Fills <!-- if:NAME --> blocks and {{placeholders}}, innermost first."""
    text = BLOCK.sub(lambda m: m.group(2) if m.group(1) in flags else '', text)
    if re.search(r'<!-- (end)?if:', text):
        raise SiteError('unbalanced template block')
    while PLACEHOLDER.search(text):
        text = PLACEHOLDER.sub(lambda m: str(resolve(m.group(1))).replace('{{', OPEN), text)
    return text.replace(OPEN, '{{')


def excerpt(text, start, end, name):
    """The lines from the first one containing `start` up to the next one containing `end`."""
    lines = text.splitlines()
    first = next((i for i, line in enumerate(lines) if start in line), None)
    last = next((i for i, line in enumerate(lines) if first is not None and i > first and end in line), None)
    if first is None or last is None:
        raise SiteError(f'{name}: no lines from {start!r} to {end!r}')
    return textwrap.dedent('\n'.join(lines[first:last])).rstrip()


def record_spans(text):
    """Each object of a JSON array with its exact source text and its line in the file."""
    decoder, at, found = json.JSONDecoder(), text.index('[') + 1, []
    while (start := text.find('{', at)) >= 0:
        value, at = decoder.raw_decode(text, start)
        found.append((value, text[start:at], text.count('\n', 0, start) + 1))
    return found


# -- The book catalog -------------------------------------------------------------

def catalog_state(state, previous):
    """One recorded revision: its input, what the load reported, and what readers see."""
    files = {f['path']: f['text'] for f in state['files']}
    before = {f['path']: f['text'] for f in previous['files']} if previous else files
    revision, current, held = state['revision'], state['current'], state['held']
    wrong = {(d['file'], d['index'], d['pointer'], d['line']) for d in state['diagnostics']}

    def record(path, index, value, source, line):
        text = esc(source)
        old = [s for _, s, _ in record_spans(before[path])] if path == 'books.json' else [before.get(path)]
        kind = '' if source in old else 'new'
        for file, position, pointer, reported in wrong:
            if file == path and position == index and pointer:
                key = pointer.lstrip('/')
                part = esc(f'{json.dumps(key)}:{json.dumps(value[key])}')
                if text.count(part) != 1 or line != reported:
                    raise SiteError(f'{path}: cannot mark {pointer}')
                text, kind = text.replace(part, f'<mark class="wrong">{part}</mark>'), 'wrong'
        number = f'<span class="line">line {line}</span>' if path == 'books.json' else ''
        return f'<li{f" class={chr(34)}{kind}{chr(34)}" if kind else ""}>{number}{text}</li>'

    sources = []
    for path in ['books.json', *sorted(p for p in files if p.startswith('authors/'))]:
        rows = [record(path, i, v, s, n) for i, (v, s, n) in enumerate(record_spans(files[path]))] if path == 'books.json' \
            else [record(path, 0, json.loads(files[path]), files[path], 1)]
        badge = ' <mark class="new">new file</mark>' if path not in before else ''
        sources.append(f'<div class="source"><p>{esc(path)}{badge}</p><ul class="records">{"".join(rows)}</ul></div>')

    books = {b['id']: b for b, _, _ in record_spans(files['books.json'])}
    if state['published']:
        author = books['b2']['author']
        name = json.loads(files[f'authors/{author}.json'])['name']
        if current['lookup'] != f'b2: {books["b2"]["title"]} by {name}':
            raise SiteError('the lookup of b2 does not name its author')
        check = (f'<ul class="checks"><li>{len(current["books"])} books and {len(current["authors"])} authors match their schemas</li>'
                 f'<li>Every <code>/author</code> names an entry in <code>authors</code></li>'
                 f'<li>Reference of <code>b2</code>: <code>"{esc(author)}"</code> resolves to <strong>{esc(name)}</strong></li></ul>')
        verdict = f'<strong>Published.</strong> The store now answers with generation <code>{current["generation"][:12]}</code>.'
    else:
        check = ''.join(
            f'<div class="diagnostic"><p><strong>{esc(d["code"])}</strong><br>{esc(d["message"])}</p>'
            f'<dl><dt>File</dt><dd>{esc(d["file"])}, line {d["line"]}</dd><dt>Item</dt><dd>{d["index"]}, counted from 0</dd>'
            f'<dt>Pointer</dt><dd><mark class="wrong">{esc(d["pointer"])}</mark></dd><dt>Collection</dt><dd>{esc(d["collection"])}</dd></dl></div>'
            for d in state['diagnostics'])
        verdict = f'<strong>Rejected.</strong> The store still answers with generation <code>{current["generation"][:12]}</code>, the one from revision 1.'

    def shelf(page, heading, extra='', compare=None):
        def row(line):
            year, rest = line.split(' ', 1)
            added = ' <span class="added">new</span>' if compare and line not in compare['books'] else ''
            return f'<li>{esc(year)} <b>{esc(rest[:rest.rindex(" (")])}</b>{added}<br>{esc(rest[rest.rindex("(") + 1:-1])}</li>'
        return (f'<div class="shelf{extra}"><h5>{esc(heading)}</h5><p class="generation" title="{page["generation"]}">'
                f'generation {page["generation"][:12]}</p><ul>{"".join(map(row, page["books"]))}</ul></div>')

    shelves = shelf(current, current['title'], compare=held)
    if not state['currentIsHeld']:
        shelves += shelf(held, 'Held since revision 1', ' held')
    why = {
        1: 'Your app keeps this snapshot for as long as it needs it. It cannot change underneath a screen or a request.',
        2: 'The load collects its errors and publishes nothing. There is no half-imported catalog: “Recovering Gracefully” does not appear, and nothing else changed either.',
        3: 'New readers get four books. A reader that still holds the first snapshot gets exactly the answers it got before, until it lets go of it.',
    }[revision]
    return (f'    <section class="state" id="revision-{revision}">\n'
            f'      <p class="verdict{"" if state["published"] else " rejected"}">{verdict}</p>\n'
            f'      <div class="stages">\n'
            f'        <div class="stage"><h4>Source files</h4>{"".join(sources)}</div>\n'
            f'        <div class="stage"><h4>Check</h4>{check}</div>\n'
            f'        <div class="stage"><h4>What readers see</h4>{shelves}</div>\n'
            f'      </div>\n      <p class="why">{why}</p>\n    </section>')


# -- The site ---------------------------------------------------------------------

class Site:
    def __init__(self, args):
        self.args = args
        self.source, self.out = os.path.abspath(args.source), os.path.abspath(args.out)
        self.config = json.loads(read(os.path.join(DESIGN, 'site.json')))
        self.base = f'/{self.config["pathPrefix"]}/'
        self.repo = f'https://github.com/{self.config["repository"]}'
        spec = self.config['version']
        found = re.search(spec['pattern'], read(os.path.join(self.source, spec['file'])))
        if not found:
            raise SiteError(f'{spec["file"]} states no version')
        self.version, sha = found.group(1), args.sha
        if args.mode == 'release' and self.version != args.tag.removeprefix('v'):
            raise SiteError(f'the source says version {self.version}, but the release is {args.tag}')
        release = args.mode == 'release'
        self.results = json.loads(self.result('results.json'))
        self.values = {
            'title': self.config['title'], 'base': self.base, 'repo_url': self.repo,
            'version': self.version, 'sha': sha, 'sha_short': sha[:7],
            'version_text': f'version {self.version}' if release else f'revision {sha[:7]}',
            'version_label': f'Documentation for {self.version}' + ('' if release else f' (preview of revision {sha[:7]})'),
            'source_tree': f'{self.repo}/tree/{sha}',
            'release_url': args.release_url or f'{self.repo}/tree/{sha}',
            'release_date': format_date(args.release_date) if args.release_date else '',
            'break': self.results['break'],
        }

    def result(self, name):
        path = os.path.join(self.args.results, name)
        if not os.path.isfile(path):
            raise SiteError(f'no result {name}')
        return read(path)

    def source_file(self, path):
        full = os.path.join(self.source, path)
        if not os.path.isfile(full):
            raise SiteError(f'the documented source has no {path}')
        return full

    # -- Placeholders ---------------------------------------------------------
    def resolve(self, key):
        if key in self.values:
            return self.values[key]
        if '|' in key:
            kind, *arguments = key.split('|')
            return getattr(self, 'part_' + kind.replace('-', '_'))(*arguments)
        kind, _, name = key.partition(':')
        if kind == 'src':
            self.source_file(name)
            return f'{self.repo}/blob/{self.args.sha}/{name}'
        if kind == 'tree':
            if not os.path.isdir(os.path.join(self.source, name)):
                raise SiteError(f'the documented source has no directory {name}')
            return f'{self.repo}/tree/{self.args.sha}/{name}'
        if kind in ('doc', 'article', 'symbol'):
            module, _, page = name.partition('/')
            route = f'{module}/documentation/{module.lower()}/{page + "/" if page else ""}'
            if not os.path.isfile(os.path.join(self.out, route, 'index.html')):
                raise SiteError(f'{{{{{key}}}}}: no page {route}')
            return route
        if key == 'catalog':
            states = json.loads(self.result('catalog-states.json'))
            return '\n'.join(catalog_state(s, states[i - 1] if i else None) for i, s in enumerate(states))
        if key == 'module-cards':
            return '\n'.join(map(self.module_card, self.config['modules']))
        if key == 'route-table':
            return self.route_table()
        raise SiteError(f'unknown placeholder {{{{{key}}}}}')

    def panel(self, label, body, copy=None, note=''):
        button = f'<button class="copy" type="button" hidden data-copy="{copy}" aria-label="Copy: {esc(label)}">Copy</button>' if copy else ''
        return f'<div class="panel"><header><span>{esc(label)}{note}</span>{button}</header>{body}</div>'

    def pre(self, text, label, identifier=''):
        css = 'tall' if text.count('\n') > 26 else ''
        return (f'<pre tabindex="0" role="region" aria-label="{esc(label)}"{f" class={chr(34)}{css}{chr(34)}" if css else ""}>'
                f'<code{f" id={chr(34)}{identifier}{chr(34)}" if identifier else ""}>{esc(text.rstrip())}</code></pre>')

    def part_code(self, identifier, label, text):
        return self.panel(label, self.pre(text, label, identifier), identifier)

    def part_tool_code(self, identifier, path):
        text = read(os.path.join(TOOLING, path))
        return self.panel('main.swift', self.pre(text, 'main.swift', identifier).replace(' class="tall"', ''), identifier)

    def part_source_file(self, path, label):
        text = read(self.source_file(path))
        name = os.path.basename(path)
        return self.panel(name, self.pre(text, name), note=f'<small>{esc(label)}</small>')

    def part_excerpt(self, path, label, start, end):
        return self.panel(label, self.pre(excerpt(read(self.source_file(path)), start, end, path), label))

    def part_terminal(self, identifier, command, result):
        return self.terminal(identifier, command, self.result(result))

    def part_command(self, name):
        run = self.results['commands'][name]
        return self.terminal(f'command-{name}', run['command'], run['stdout'] + run['stderr'], run['status'])

    def terminal(self, identifier, command, output, status=None):
        shown = f'<pre class="command"><code id="{identifier}">{esc(command)}</code></pre>'
        end = '' if status is None else f'<div class="status">Exit status {status}</div>'
        return self.panel('Command and output', shown + self.pre(output, f'Output of {command}') + end, identifier)

    def part_rendered(self, name, label):
        page = ('<!doctype html><meta name="color-scheme" content="light dark"><style>body{font:16px/1.55 system-ui,sans-serif;margin:20px}'
                'table{border-collapse:collapse}td,th{border:1px solid #8886;padding:4px 10px;text-align:left}</style>' + self.result(name))
        return f'<iframe sandbox="" loading="lazy" title="{esc(label)}" srcdoc="{esc(page)}"></iframe>'

    def route_table(self):
        route = self.results['commands']['route']
        static, served = self.result('website-static.html'), self.result('website-route.html')
        if static != served or not route['identical']:
            raise SiteError('the static page and the route differ')
        size = len(static.encode())
        return ('          <table class="facts-table"><caption>Compared in this build</caption>'
                '<thead><tr><th scope="col">Way</th><th scope="col">Result</th></tr></thead><tbody>'
                f'<tr><th scope="row"><code>--render-static</code></th><td>{size} bytes of HTML</td></tr>'
                f'<tr><th scope="row"><code>GET /articles</code></th><td>Status {route["status"]}, {route["bytes"]} bytes, <code>{esc(route["contentType"])}</code></td></tr>'
                '<tr><th scope="row">Difference</th><td>None, byte for byte</td></tr></tbody></table>')

    def module_card(self, module):
        name = module['name']
        entry = module['entry']
        links = [f'<a href="{self.resolve(f"symbol:{name}/{entry.lower()}")}"><code>{entry}</code></a>']
        for path in sorted(glob.glob(os.path.join(self.out, name, 'data/documentation', name.lower(), '*.json'))):
            page = json.loads(read(path))
            if page.get('metadata', {}).get('role') == 'article':
                slug = os.path.basename(path)[:-len('.json')]
                links.append(f'<a href="{self.resolve(f"article:{name}/{slug}")}">{esc(page["metadata"]["title"])}</a>')
        return (f'      <li><a class="name" href="{self.resolve("doc:" + name)}">{name}</a><p>{esc(module["text"])}</p>'
                f'<p class="more">{" · ".join(links)}</p></li>')

    # -- Output ---------------------------------------------------------------
    def docc(self):
        built = read(os.path.join(self.args.archives, 'modules.txt')).split()
        names = [m['name'] for m in self.config['modules']]
        if sorted(built) != sorted(names):
            raise SiteError(f'archives {built} differ from the modules of site.json')
        theme = read(os.path.join(DESIGN, 'theme-settings.json'))
        style = f'<style>{read(os.path.join(DESIGN, "docc.css"))}</style>'
        header = render(read(os.path.join(DESIGN, 'docc-header.html')), set(), self.resolve)
        for name in names:
            target = os.path.join(self.out, name)
            shutil.copytree(os.path.join(self.args.archives, f'{name}.doccarchive'), target)
            if f'var baseUrl = "{self.base}{name}/"' not in read(os.path.join(target, 'index.html')):
                raise SiteError(f'{name}: the archive is not built for {self.base}{name}/')
            write(os.path.join(target, 'theme-settings.json'), theme)
            for page in glob.glob(os.path.join(target, '**', '*.html'), recursive=True):
                text, count = re.subn(r'(<body[^>]*>)', lambda m: f'{m.group(1)}<template id="custom-header">{header}</template>',
                                      read(page), count=1)
                if count != 1 or text.count('id="custom-header"') != 1:
                    raise SiteError(f'{page}: cannot add the header bar')
                if text.count('</head>') != 1:
                    raise SiteError(f'{page}: cannot add the styles')
                text = text.replace('</head>', f'{style}</head>')
                write(page, text)
            # DocC serves nothing useful at the archive root.
            route = f'{self.base}{name}/documentation/{name.lower()}/'
            write(os.path.join(target, 'index.html'),
                  f'<!doctype html><html lang="en"><head><meta charset="utf-8"><title>{name}</title>'
                  f'<meta http-equiv="refresh" content="0; url={route}"></head>'
                  f'<body><p><a href="{route}">Open the {name} reference</a></p></body></html>\n')

    def build(self):
        if os.path.exists(self.out) and os.listdir(self.out):
            raise SiteError(f'{self.args.out} is not empty')
        os.makedirs(self.out, exist_ok=True)
        self.docc()
        shutil.copytree(self.args.results, os.path.join(self.out, 'results'))
        for name in ('site.css', 'site.js', 'favicon.svg'):
            shutil.copy2(os.path.join(DESIGN, name), os.path.join(self.out, name))
        # Release 1.0 has the card template in the program itself; later sources share it in PreparedArticle.
        shared = os.path.isfile(os.path.join(self.source, 'Examples/Blog/Sources/PreparedArticle/PreparedArticle.swift'))
        flags = {self.args.mode, 'sharedcard' if shared else 'inlinecard'}
        if os.path.isfile(os.path.join(self.args.results, 'database-catalog.txt')):
            flags.add('database')
        write(os.path.join(self.out, 'index.html'), render(read(os.path.join(DESIGN, 'index.html')), flags, self.resolve))
        write(os.path.join(self.out, '404.html'), render(NOT_FOUND, flags, self.resolve))
        write(os.path.join(self.out, 'build-info.json'), json.dumps({
            'project': self.config['title'], 'repository': self.config['repository'], 'mode': self.args.mode,
            'version': self.version, 'tag': self.args.tag or None, 'commit': self.args.sha,
            'releaseURL': self.args.release_url or None, 'releaseDate': self.args.release_date or None,
            'toolingCommit': self.args.tooling_sha, 'pathPrefix': self.base,
            'modules': {m['name']: f'{m["name"]}/documentation/{m["name"].lower()}/' for m in self.config['modules']},
        }, indent=2) + '\n')


NOT_FOUND = '''<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="light dark"><title>Page not found · {{title}}</title>
<link rel="stylesheet" href="{{base}}site.css"><link rel="icon" href="{{base}}favicon.svg" type="image/svg+xml"></head>
<body><main class="page"><div class="wrap">
<h1>Page not found</h1>
<p class="lead">This address is not part of the documentation for {{version_text}}. A page may have moved between releases.</p>
<p class="actions"><a class="button primary" href="{{base}}">Home</a> <a class="button" href="{{base}}#reference">API reference</a></p>
</div></main></body></html>
'''


def format_date(stamp):
    day = datetime.datetime.fromisoformat(stamp.replace('Z', '+00:00'))
    return f'{day.day} {day.strftime("%B %Y")}'


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    parser.add_argument('--source', required=True, help='the documented checkout')
    parser.add_argument('--sha', required=True, help='its commit')
    parser.add_argument('--tooling-sha', required=True)
    parser.add_argument('--archives', required=True, help='output of Scripts/Docs/docc.sh')
    parser.add_argument('--results', required=True, help='output of Scripts/Docs/results.py')
    parser.add_argument('--out', required=True)
    parser.add_argument('--mode', choices=['release', 'preview'], required=True)
    parser.add_argument('--tag', default='')
    parser.add_argument('--release-url', default='')
    parser.add_argument('--release-date', default='')
    args = parser.parse_args(argv)
    if args.mode == 'release' and not (args.tag and args.release_url and args.release_date):
        parser.error('--mode release needs --tag, --release-url and --release-date')
    try:
        site = Site(args)
        site.build()
    except SiteError as error:
        print(f'error: {error}', file=sys.stderr)
        return 1
    print(f'site for {site.version} ({args.mode}, {args.sha[:7]}) in {args.out}')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
