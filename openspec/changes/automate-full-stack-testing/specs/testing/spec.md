## ADDED Requirements

### Requirement: Unattended full-stack test
A full-stack test SHALL run without a person: reset a lab guest to a pristine image, seed its certificates, apply every role through `playbooks/site.yml`, run `lab.sh verify`, and report failure if any step fails. It SHALL be runnable as one command and SHALL run on a schedule or trigger.

#### Scenario: Cross-role regression
- **WHEN** a change makes one role break another on a fresh host
- **THEN** the next unattended run fails and names the failing playbook or verify check
