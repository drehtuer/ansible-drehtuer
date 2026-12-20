## MODIFIED Requirements

### Requirement: Rendered with Antora
`invoke docs` SHALL render the documentation with Antora into `public/`, and a workflow in ansible-forgejo SHALL commit it from this repository's `main` to the `gh-pages` branch within 15 minutes of a change to `main` and on manual dispatch. The push mirror SHALL carry `gh-pages` to GitHub, where Pages deploys from that branch without GitHub Actions. Neither `public/` nor `build/` SHALL be committed to `main` or any branch other than `gh-pages`.

#### Scenario: Broken cross-reference
- **WHEN** a page's `xref` names a page that does not exist
- **THEN** the Antora build fails instead of rendering a dead link

#### Scenario: Republishing by hand
- **WHEN** the publishing workflow in ansible-forgejo is dispatched by hand, even though `main` has not moved since the last publication
- **THEN** `gh-pages` gains a commit with the current rendering, and the GitHub Pages site shows it after the next mirror push
