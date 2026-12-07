# deploy-stamp Specification

## Purpose

Record on the host which commit of this repository produced each deployed component (`roles/deploy_stamp`), so that a restore can tell whether a backup and the repository it is restored against fit each other.

## Requirements

### Requirement: One stamp file per component
The role SHALL write `<deploy_stamp.dir>/<deploy_stamp_component>.commit` (default directory `/var/lib/ansible/deployed`, root-owned 0755; file 0644) holding the commit and a newline and nothing else. Stamps SHALL be per component rather than per host, because playbooks can be run individually; only a `site.yml` run makes the whole set agree.

#### Scenario: A single playbook run
- **WHEN** `playbooks/monitoring.yml` completes
- **THEN** `/var/lib/ansible/deployed/monitoring.commit` holds the commit that run deployed
- **AND** every other component's stamp is unchanged

### Requirement: The stamp identifies the exact working tree
The commit SHALL be read once per run on the controller with `git describe --always --dirty --abbrev=40` in the repository root, so a tree with modified tracked files is recorded as `<sha>-dirty` and the hash is always the full 40 characters. The read SHALL run in check mode too and never report a change. Untracked files are not seen by `--dirty`, a known limit.

#### Scenario: Uncommitted edits
- **WHEN** a playbook runs from a working tree with a modified tracked file
- **THEN** the stamp reads `<40-hex-sha>-dirty`

#### Scenario: Drift check
- **WHEN** `invoke check-drift` runs
- **THEN** the stamp is compared against the real current commit rather than skipped

### Requirement: The stamp carries no timestamp
The stamp file SHALL NOT contain a timestamp, so an unchanged commit leaves it untouched and `invoke check-drift` reports no change. The file's mtime records when this host first received that commit for that component.

#### Scenario: Re-running the same commit
- **WHEN** a playbook is run twice from the same clean commit
- **THEN** the second run reports the stamp task as unchanged and the mtime is kept

### Requirement: A component is stamped only after it deployed
Every playbook SHALL list `deploy_stamp` after the role it stamps, with `deploy_stamp_component` set to that component and the same tag as that role, so a role that fails aborts the play before the stamp is written and `--tags <role>` also stamps it.

#### Scenario: Deploy failure
- **WHEN** a role fails part-way through its playbook
- **THEN** no new stamp is written for that component

### Requirement: The component name is mandatory
The role SHALL fail at its first task, with a message naming how to pass it from the playbook, when `deploy_stamp_component` is undefined or empty. The variable SHALL NOT be marked required in the argument spec, because it never comes from inventory and the static tests validate specs against the test inventory alone.

#### Scenario: Playbook without a component
- **WHEN** a playbook includes `deploy_stamp` without `deploy_stamp_component`
- **THEN** the run fails before anything is written
