## MODIFIED Requirements

### Requirement: The database precedes Nextcloud and the backup
`database` SHALL run before `cloud`, because Nextcloud's file locking uses the shared Redis and an unreachable Redis makes Nextcloud return errors rather than degrade, and because Nextcloud's database lives in the shared PostgreSQL; and before `backup`, which dumps what PostgreSQL holds.

#### Scenario: Ordering in site.yml
- **WHEN** `site.yml` runs
- **THEN** `database` (in `site-platform`) completes before `cloud` (in `site-web`) and `backup` (in `site-ops`)
