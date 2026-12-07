## MODIFIED Requirements

### Requirement: Playbook targets and the --hosts guard
Every playbook SHALL target the inventory group of hosts its role belongs on rather than `all`, and `invoke run-playbook` SHALL still refuse to run without `--hosts`, so that no run defaults to both the production and the test hosts. `--hosts` accepts a group (`production`, `testlab`, `testlab_vm`, `testlab_metal`) or a host name and is passed to Ansible as `--limit`.

#### Scenario: Missing --hosts
- **WHEN** `invoke run-playbook --playbook=playbooks/http.yml` runs without `--hosts`
- **THEN** it exits non-zero with a message naming the groups, and no playbook is started

#### Scenario: Narrowed run
- **WHEN** it runs with `--hosts=testlab_vm`
- **THEN** `ansible-playbook` is invoked with `--limit 'testlab_vm'` and `--become`

#### Scenario: Host outside a role's group
- **WHEN** `site.yml` runs on a host that is not in a role's group
- **THEN** that role's playbook matches no host and the role is not applied there
