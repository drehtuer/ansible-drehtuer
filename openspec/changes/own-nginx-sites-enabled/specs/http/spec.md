## ADDED Requirements

### Requirement: Undeclared vhosts are removed
The role SHALL remove every `*.conf` vhost in `/etc/nginx/sites-enabled/`, together with its `sites-available` file, that is neither one of the role's own vhosts (`http_to_https`, `default_server`, the `http.sites` entries) nor declared by an application role. Files that are not `*.conf`, such as `.htpasswd`, SHALL be left alone.

#### Scenario: Site dropped from http.sites
- **GIVEN** a site was deployed from `http.sites` and is then removed from the list
- **WHEN** the http role runs
- **THEN** its `sites-enabled` link and `sites-available` file are removed and nginx no longer serves it

#### Scenario: Application vhost
- **GIVEN** an application role has declared and deployed its vhost
- **WHEN** the http role runs
- **THEN** that vhost is left in place

### Requirement: Conflicting server names fail the run
After enabling vhosts the role SHALL run `nginx -T` and fail when nginx reports a `conflicting server name`, since nginx otherwise serves only the first-loaded vhost and `nginx -t` still succeeds.

#### Scenario: Two vhosts claim one name
- **WHEN** two enabled vhosts declare the same `server_name` on the same port
- **THEN** the http role fails and names the conflict
