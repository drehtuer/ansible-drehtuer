# documentation Specification

## Purpose

Defines the project documentation: AsciiDoc pages and the OpenSpec tree kept in the repository, rendered by `invoke docs` into one Antora site that is published to GitHub Pages and references no third party.

## Requirements

### Requirement: AsciiDoc first
Project documentation SHALL be AsciiDoc: `README.adoc` and the pages under `doc/`. Markdown SHALL be used only where a tool reads nothing else: the OpenSpec tree under `openspec/` and the `.claude/skills/*/SKILL.md` files.

#### Scenario: A new documentation page
- **WHEN** a new page is added
- **THEN** it is written as `doc/<NAME>.adoc` unless it belongs to OpenSpec or a skill

### Requirement: Status and backlog live in OpenSpec
What the host does SHALL be recorded as requirements in `openspec/specs/<capability>/spec.md`, and open work as one change per item under `openspec/changes/<name>/`; `doc/STATUS.adoc` and `doc/TODO.adoc` are replaced by them and SHALL NOT be reintroduced. A change SHALL be archived only once its outcome is verified on the host, and a behavior change SHALL update the affected spec in the same change.

#### Scenario: New open work
- **WHEN** a gap or follow-up is found
- **THEN** it becomes a change under `openspec/changes/`, listed by `openspec list`

#### Scenario: Behavior changes
- **WHEN** a code change alters what a role does
- **THEN** the matching spec is updated directly or through the change's delta and `openspec archive`

### Requirement: Specs are validated strictly
The OpenSpec tree SHALL pass `openspec validate --all --strict --no-interactive`, run by `invoke lint-specs` and as part of `invoke lint`.

#### Scenario: Scenario without an outcome
- **WHEN** a requirement has a scenario with no THEN line
- **THEN** `invoke lint` fails

### Requirement: Rendered with Antora
`invoke docs` SHALL render the documentation with Antora into `public/`, and `.github/workflows/docs.yml` SHALL publish it to GitHub Pages on every push to `main` and on demand. Neither `public/` nor `build/` SHALL be committed.

#### Scenario: Broken cross-reference
- **WHEN** a page's `xref` names a page that does not exist
- **THEN** the Antora build fails instead of rendering a dead link

### Requirement: The component is assembled, not the sources moved
`invoke docs` SHALL assemble the Antora component under `build/antora` from the sources, leaving the sources where they are: `README.adoc` becomes `index.adoc`, each page under `doc/` keeps its name, the shared attributes include is dropped, `include::LICENSE[]` becomes a partial, and `link:{url-doc-*}`/`link:{url-skill-*}` attributes become `xref`s. `.claude/CLAUDE.adoc` and `doc/.attributes-page.adoc` SHALL NOT be published.

#### Scenario: A page read on GitHub and on the site
- **WHEN** a page links another through a `url-doc-` attribute
- **THEN** the link works on GitHub as written and as an `xref` on the site

### Requirement: Markdown converted through kramdoc
Markdown sources SHALL be converted to AsciiDoc with `kramdoc` before Antora reads them, never handed to asciidoctor directly, so front matter and tables render correctly. Each skill becomes `skill-<name>.adoc`.

#### Scenario: Skill page
- **WHEN** `.claude/skills/testlab/SKILL.md` is published
- **THEN** it appears as the page "Skill: testlab" with its tables rendered

### Requirement: OpenSpec rendered into the site
`invoke docs` SHALL render every main spec as `spec-<capability>.adoc` and every open change (a directory under `openspec/changes/` with a `proposal.md`, excluding `archive/`) as one `change-<name>.adoc` page joining its proposal, design, tasks and spec deltas. A `specs.adoc` and a `changes.adoc` index SHALL list them, nested under those entries in the navigation after the overview.

#### Scenario: Archived change
- **WHEN** a change is moved to `openspec/changes/archive/`
- **THEN** it no longer appears on the site

#### Scenario: Navigation
- **WHEN** the site is built
- **THEN** the navigation lists the overview, the specifications, the changes, then the remaining pages and skills

### Requirement: No local paths in the published site
The site SHALL carry no "Edit this Page" link: `edit_url` is disabled in `antora-playbook.yml`, and the `file://` link Antora derives for a worktree source SHALL be stripped from every generated page.

#### Scenario: Built on a runner
- **WHEN** the site is built in CI
- **THEN** no page contains a `file://` path into the build machine

### Requirement: No third-party references in the site
The published site SHALL load nothing from a third party: Antora copies its UI's CSS and JavaScript into the output under `_/`. Fetching the UI bundle SHALL be the build's only network dependency.

#### Scenario: Reader opens a page
- **WHEN** a page is loaded in a browser
- **THEN** every stylesheet and script comes from the site itself

### Requirement: One UI partial overridden
The default Antora UI SHALL be used unmodified except for `docs-ui/partials/header-content.hbs`, supplied through `ui.supplemental_files`, which replaces the demo navbar with the site title alone and has no burger button.

#### Scenario: Header
- **WHEN** a page is rendered
- **THEN** the header shows the site title and no Products, Services or Download entries

### Requirement: AsciiDoc structure is linted
Every `.adoc` file SHALL render with `asciidoctor --failure-level=WARN` without warnings, checked by `invoke lint-docs` and the AsciiDoc job of `lint.yml`, so a dropped table cell, a missing include or a skipped section level fails.

#### Scenario: Unescaped pipe in a table cell
- **WHEN** a table cell contains an unescaped `|`
- **THEN** the lint fails instead of silently dropping the rest of the page

### Requirement: Production host prerequisites
The documentation SHALL describe everything a new production host needs before and outside of Ansible: the base OS release and image, the disk layout, bootstrap access until the `users` and `sshd` roles have run, the network addresses and reverse DNS, the DNS delegation and secondary setup for every served domain, and the outside accounts whose credentials the roles read.

#### Scenario: Rebuilding on a new host
- **WHEN** the server has to be rebuilt on a new machine
- **THEN** the documentation lists every step needed before `playbooks/site.yml` can run there

### Requirement: Day-2 runbook
The documentation SHALL include a runbook, `doc/RUNBOOK.adoc`, with an ordered, followable procedure for each recurring or emergency operation: rotating the vault password, rotating a user or mail password, restoring a host from scratch, adding a host, renewing host SSH keys, rotating a TSIG secret, rolling a DNSSEC key, rotating DKIM keys and seeding the Bayes classifier.

#### Scenario: Rotating a TSIG secret under pressure
- **WHEN** an operator needs to rotate a zone's TSIG secret
- **THEN** the runbook gives the steps in order, including updating the secondaries' console and checking that transfers still succeed
