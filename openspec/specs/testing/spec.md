# testing Specification

## Purpose

Defines the test layers that make the first real run against a host uneventful: static tests against a fake inventory, molecule scenarios per role, deployment tests on disposable lab hosts, and a drift check against the real hosts. `doc/TESTING.adoc` documents how to run them.

## Requirements

### Requirement: Static tests need no host
`invoke test-static` SHALL run `tests/static.yml` against `inventories/test`, contacting no host and installing nothing. It SHALL validate every role's `meta/argument_specs.yml` and render every `*.j2` template of every role, so a role and its inventory drifting apart, a Jinja error or an undefined variable fails without a host.

#### Scenario: Template references an undefined variable
- **WHEN** a template uses a variable the test inventory does not define
- **THEN** `invoke test-static` fails, because templates are rendered from the test inventory alone

### Requirement: Static tests cover risky template branches
The static tests SHALL render the conditional branches where silent wrong-output bugs live: the firewall rules once per address family, asserting the two differ; the `nsd` zone template once per zone, asserting one distinct TSIG key name per zone; the Grafana dashboards parsed as JSON, including `uptime.json.j2` with probes and exporters off; and the post-quantum key exchange settings with and without ML-KEM support.

#### Scenario: Key exchange settings regress
- **WHEN** the branch for a host without ML-KEM names a post-quantum group, or the branch with it does not
- **THEN** the static tests fail

### Requirement: Alert rules are checked offline
`invoke test-alerts` SHALL render every alert rule file and `prometheus.yml` from `inventories/test`, once with every optional part on and once off, and pass them through `promtool check rules` and `promtool check config`. It SHALL use the promtool of the release `monitoring.prometheus` pins, verified by its checksum. As it may download that release, it SHALL NOT be part of `invoke test-static`.

#### Scenario: Broken rule behind a condition
- **WHEN** a rule deployed only with DNSSEC enabled has a syntax error
- **THEN** `invoke test-alerts` fails, although the test inventory has DNSSEC off

### Requirement: Alerts are proven to fire
`promtool test rules` SHALL run `tests/alerts/*.test.yml`, which check for rules that could be valid and still never fire that they fire on the fault, only after their `for:`, and not in the healthy case: at least `NsdZoneNotPropagated`, `ServedCertificatesDisagree`, `KernelOutdated`, `SecurityNoticeUnpatched` and the Spamhaus failure rules.

#### Scenario: Metric renamed in a rule
- **WHEN** a tested rule names a metric that does not exist
- **THEN** its unit test fails, although `promtool check rules` accepts the rule

### Requirement: Fake test inventory
`inventories/test/` SHALL be a complete, deliberately fake and unencrypted inventory: a host that does not exist, the domain `test.invalid`, documentation-range addresses, throwaway passwords and a throwaway SSH key. Nothing SHALL ever be deployed from it, and it SHALL be kept complete enough to render every template, since it is also the working example of every role's inputs.

#### Scenario: CI without the vault password
- **WHEN** the static tests run in CI
- **THEN** they succeed without any vault password because nothing in the test inventory is vaulted

### Requirement: New role options reach both input sets
A new required option in a role's argument spec SHALL be added both to `inventories/test` and to the role's `defaults/main.yml`, because the static tests read the full test inventory while some molecule scenarios run on the role's own defaults.

#### Scenario: Option added only to the inventories
- **WHEN** a required option is added to the argument spec and the inventories but not to the defaults
- **THEN** `invoke test-static` passes and `molecule converge` fails with "missing required arguments"

### Requirement: Molecule proves convergence and idempotence
Each molecule scenario SHALL converge its role in a systemd-enabled, privileged container from an init-enabled Ubuntu image, converge it a second time and fail if anything reports changed, then destroy the container. `invoke test-molecule` SHALL discover scenarios from `roles/*/molecule/*/molecule.yml`, and `--role` SHALL select one or more.

#### Scenario: Non-idempotent task
- **WHEN** a task reports changed on the second converge
- **THEN** the scenario fails

#### Scenario: Unknown role
- **WHEN** `invoke test-molecule --role=<name>` names a role without a scenario
- **THEN** it exits non-zero listing the roles that have one

### Requirement: Molecule scenarios are self-contained
Each scenario SHALL carry its inputs inline in `converge.yml`, refresh the apt cache in `prepare.yml`, and set `ANSIBLE_ROLES_PATH` in `molecule.yml`, so `molecule test` works from the role directory alone. Production behavior SHALL NOT change for a scenario: container limits are handled by scenario-only fixtures (generated and removed by `prepare.yml`/`cleanup.yml`) or by skipping a dedicated tag through `provisioner.options.skip-tags`.

#### Scenario: sshd host keys in CI
- **WHEN** the `sshd` scenario runs without the vault password
- **THEN** `prepare.yml` generates throwaway keys under the expected `.aes256` names and `cleanup.yml` removes them

### Requirement: Molecule coverage
Molecule scenarios SHALL exist for `apt`, `cron`, `users`, `sshd`, `time`, `system` and `monitoring`. `monitoring` covers its collection half only (its Grafana tasks are skipped by tag). `monitoring`, `sshd` and `system` SHALL each have a `verify.yml` that asserts the role's end state in the container, not only its convergence.

#### Scenario: Monitoring scenario
- **WHEN** the `monitoring` scenario runs
- **THEN** it fails if Prometheus, Alertmanager or node_exporter listens on a wildcard address, a scrape target is down, a rule fails to load, or the Watchdog alert is not routed to the mail receiver

#### Scenario: sshd scenario
- **WHEN** `sshd -T` in the converged container shows root login or password authentication enabled, or a non-hybrid key exchange
- **THEN** the `sshd` scenario's verify step fails

#### Scenario: system scenario
- **WHEN** `modprobe --dry-run` in the converged container would load a blocked module, or a configured locale was not generated
- **THEN** the `system` scenario's verify step fails; the hosts file is not checked there, since Docker bind-mounts it and the scenario skips that task

### Requirement: CI runs the molecule scenarios
The CI matrix in `.github/workflows/test.yml` SHALL list the roles with a scenario explicitly, since CI does not discover them; adding a scenario SHALL add the role to that list.

#### Scenario: Adding a scenario
- **WHEN** `roles/<role>/molecule/default/` is added
- **THEN** `invoke test-molecule` picks it up and the role is also added to the CI matrix

### Requirement: CI order
CI SHALL run the static tests before the molecule scenarios, which depend on them, and the alert rule and pinned-checksum checks as separate jobs, since both need the network, on every push to `main` and every pull request.

#### Scenario: Template fails to render
- **WHEN** the static job fails
- **THEN** no molecule container is started

### Requirement: Deployment tests on disposable hosts
The `testlab` group SHALL hold disposable hosts that are never part of the served infrastructure and are never backed up: `testlab_vm` (`yuggoth`, the default, a QEMU/KVM guest inside the Dev Container that `vm.sh reset` returns to a pristine cloud image; `hastur`, the guest for the `upgrade` role) and `testlab_metal` (`nyarlathotep`, a LAN machine rolled back by LVM snapshot). Deployment tests SHALL run locally only.

#### Scenario: Default target
- **WHEN** a role is tried on a real system before production
- **THEN** it is deployed to `yuggoth` with `--hosts=yuggoth`, never to a group that holds more than one guest

### Requirement: Lab verification asserts an end state
`lab.sh verify` SHALL assert the end state of a deployed guest, not an exit status: the expected units active, public ports listening, loopback-only services bound to loopback only, `nginx -t`, `sshd -t` and `postfix check` clean, the INPUT policy at DROP, a real TLS handshake on 443 using a served name as SNI, and, where OpenSSL has ML-KEM, the hybrid key exchange negotiated on 443, 993, 25 and 587 and first in `sshd -T`.

#### Scenario: Loopback service on a wildcard
- **WHEN** a service in the loopback list listens on `0.0.0.0`
- **THEN** `verify` reports it as FAIL

### Requirement: Drift check against the real hosts
`invoke check-drift` SHALL run the real playbooks against the `production` group by default in `--check --diff` mode, changing nothing, and SHALL run locally only, since it needs the vault password and SSH access. It SHALL exit non-zero when any playbook reports problems, as a prompt to read the output rather than as proof of drift.

#### Scenario: Manual change on the host
- **WHEN** a setting managed by a role was changed by hand on `carcosa`
- **THEN** `invoke check-drift` shows the diff for the playbook that manages it

### Requirement: Tests read the files that ship
A test fixture SHALL load the file that is deployed (for example through `vars_files`) rather than retype the expression it checks, and an assertion SHALL be shown to fail against a deliberately broken input before it is trusted.

#### Scenario: Retyped expression
- **WHEN** a fixture would copy an expression from a role instead of loading the role's file
- **THEN** it is rewritten to load the file, so it can only pass if the shipped file is right

### Requirement: The default lab guest runs production's release
The default lab guest (`yuggoth`) SHALL be created from the cloud image of the Ubuntu release production runs, so a lab deploy rehearses what `carcosa` will do without an override. The upgrade rehearsal guest (`hastur`) SHALL track production's release as well; an older release is used only for a single run through `LAB_VM_RELEASE`.

#### Scenario: Resetting the default guest
- **WHEN** `vm.sh reset` runs without `LAB_VM_RELEASE`
- **THEN** `yuggoth` boots the same Ubuntu release as `carcosa`

### Requirement: Molecule runs production's release
Every molecule scenario SHALL use an init-enabled container image of the Ubuntu release production runs.

#### Scenario: Converging sshd
- **WHEN** the `sshd` scenario converges
- **THEN** it takes the same ML-KEM branch a production host takes
