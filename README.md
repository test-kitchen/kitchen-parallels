# Test Kitchen development

This Bridgetown site documents current Test Kitchen driver development.
It includes progress summaries, architecture decisions and capability evidence.
The main Test Kitchen documentation and the driver repositories remain the
source for released behaviour.

## Build locally

Use Ruby 3.4 and run:

```sh
bundle install
bundle exec bridgetown build
```

Serve `output/` with any static HTTP server. The site requires no JavaScript
build.

## Publish

The site source lives on `docs-site-source` in the Parallels driver repository.
GitHub Pages publishes the root of the separate `gh-pages` branch. Build the
site with the repository's project path:

```sh
BRIDGETOWN_ENV=production PAGES_BASE_PATH=/kitchen-parallels bundle exec bridgetown build
```

Copy the generated `output/` contents to a checkout of `gh-pages`, removing
obsolete generated pages. Keep `.nojekyll`, then commit and push. This keeps
site changes outside the driver's release branch.

## Update content

Edit progress in `src/progress/`, decisions in `src/decisions/`, and capability
reports in `src/gap-analysis/`. Keep the evidence and source links with the
result. Label proposals and test-only evidence explicitly. When adding a new
decision, also add it to the decisions index.

Imported documents keep links to their upstream sources. See the source
repositories for their copyright and licensing terms.
