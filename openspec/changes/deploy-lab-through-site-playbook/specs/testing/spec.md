## ADDED Requirements

### Requirement: Lab deploys follow the build order
A full lab deploy (`lab.sh deploy` without arguments) SHALL apply the roles through `playbooks/site.yml` or its stages, so the lab exercises the same order and the same set of roles as a production build, with no second list of playbooks to keep in step.

#### Scenario: Deploying a pristine guest
- **WHEN** `lab.sh deploy` runs without arguments on a pristine guest
- **THEN** every role imported by `site.yml` is applied in its order, and `fail2ban` starts because `http` and `imap` ran before it
