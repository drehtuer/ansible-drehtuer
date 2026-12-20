## MODIFIED Requirements

### Requirement: Rendered with Antora
`invoke docs` SHALL render the documentation with Antora into `public/`, and `.forgejo/workflows/docs.yml` SHALL commit it to the `gh-pages` branch on every push to `main` and on a manual dispatch guarded to `main`. The push mirror SHALL carry `gh-pages` to GitHub, where Pages deploys from that branch without GitHub Actions. Neither `public/` nor `build/` SHALL be committed to `main` or any branch other than `gh-pages`.

#### Scenario: Broken cross-reference
- **WHEN** a page's `xref` names a page that does not exist
- **THEN** the Antora build fails instead of rendering a dead link

#### Scenario: Republishing by hand
- **WHEN** the docs workflow is dispatched by hand on `main`
- **THEN** `gh-pages` gains a commit with the current rendering, and the GitHub Pages site shows it after the next mirror push
