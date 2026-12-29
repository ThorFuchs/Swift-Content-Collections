# Documentation site

`.github/workflows/docs-site.yml` builds one static site and publishes it on GitHub Pages under
`/Swift-Content-Collections/`: the landing page, the recorded results of the examples and the DocC reference
of all six library products. Everything runs on Linux in the pinned Swift 6.4.2 image.

## What is shown

The published site documents the newest stable release and nothing newer: its DocC catalogs, examples and
lockfiles. The page design and the scripts come from the commit the workflow runs on. `build-info.json` names
both commits.

No result on the page is written by hand. `Scripts/Docs/results.py` runs the CLI, the examples and the quick
starts and compares them with the reference files next to the examples. The three catalog states come from
`Documentation/Site/CatalogStates`, a small package that loads the book catalog of `Examples/CoreOnly` and
records its generations and diagnostics as JSON.

The page describes only what the documented release contains. The section about databases and incomplete downloads stands
between `<!-- if:sources -->` and `<!-- endif:sources -->` and appears once the release has the example `IncompletePages`
(1.1). It links to Swift Content Engine for SQLite and runs nothing from `Examples/SQLite`, so it builds for releases with
and without that directory.

| File | Purpose |
| --- | --- |
| `Documentation/Site/index.html`, `site.css`, `site.js` | the page; `{{…}}` is filled from sources and results |
| `Documentation/Site/theme-settings.json`, `docc.css`, `docc-header.html` | colors and header bar of the DocC pages |
| `Documentation/Site/QuickStart/` | the two programs under "Get started", built and run as shown |
| `Scripts/Docs/site.sh` | runs all steps: `docc.sh`, `results.py`, `site.py`, `check-site.py` |
| `Scripts/Docs/browser-check.js` | tries the finished site in Chromium and takes screenshots |
| `Scripts/Docs/resolve-release.py` | selects the release and checks it again before publishing |

## Build it locally

```console
bash Scripts/Docs/site.sh --out /tmp/site --work /tmp/site-work
python3 Scripts/Docs/serve.py /tmp/site
```

Both directories must be new or empty. The server uses the real path prefix, so open
`http://127.0.0.1:8000/Swift-Content-Collections/`. For the browser check, install `playwright-core` outside
the checkout and point `NODE_PATH` at it:

```console
BROWSER_CHANNEL=chrome node Scripts/Docs/browser-check.js /tmp/site /tmp/screenshots
```

## Pull requests

A pull request that touches the site, the sources or the examples gets a preview of its head: the artifacts
`docs-site-preview-<commit>` and `docs-site-screenshots`. It is marked as a preview and never published.
To look at it, unpack `docs-site.tar.gz` and run `serve.py` on the directory.

A change to documentation alone does not start the macOS and iOS job of `ci.yml`. `Scripts/changed-areas.py`
holds the list of such paths. Every other path, and every mixture, runs that job.

## Set up once

1. **Settings › Pages › Build and deployment › Source:** GitHub Actions.
2. **Settings › Environments › `github-pages` › Deployment branches and tags:** allow the branch `main` and
   the tag pattern `*.*.*`. A release runs on its tag, a manual build on `main`.
3. **Actions › Documentation site › Run workflow** on `main` publishes the newest stable release. Until step 1
   is done the deploy job fails and nothing is public.

## Publish

Publishing a stable release starts the workflow by itself. Drafts, prereleases and older releases are not
published. Only the `deploy` job may write to Pages. Directly before it publishes, it asks GitHub again
whether its tag is still the newest stable release and still points to the commit that was built. Afterwards
it reads `build-info.json` and a deep page from the live site.

To repair the site or to publish a change of the design, run the workflow manually on `main`. It rebuilds the
newest stable release with the tooling of `main`. A failed run leaves the published site as it was. To return
to an earlier design, revert the change on `main` and run the workflow again.

The release event uses the tooling at the tag. A release made before this workflow existed is therefore
published only by the manual run.
