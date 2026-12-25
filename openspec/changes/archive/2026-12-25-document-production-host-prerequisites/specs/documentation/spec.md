## ADDED Requirements

### Requirement: Production host prerequisites
The documentation SHALL describe everything a new production host needs before and outside of Ansible: the base OS release and image, the disk layout, bootstrap access until the `users` and `sshd` roles have run, the network addresses and reverse DNS, the DNS delegation and secondary setup for every served domain, and the outside accounts whose credentials the roles read.

#### Scenario: Rebuilding on a new host
- **WHEN** the server has to be rebuilt on a new machine
- **THEN** the documentation lists every step needed before `playbooks/site.yml` can run there
