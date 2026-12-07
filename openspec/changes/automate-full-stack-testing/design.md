## Context

The lab guest is a QEMU/KVM VM inside the Dev Container (`vm.sh`), reset to a pristine Ubuntu cloud image in seconds, with a serial console. Deploying needs the vault password, because `group_vars/testlab/` vaults its credentials. CI deliberately has no vault password. `lab.sh verify` already turns the end state into ok/FAIL lines and a non-zero exit.

## Goals / Non-Goals

**Goals:**
- A cross-role regression is found without anyone starting a run by hand.
- One command reproduces the automated run locally.

**Non-Goals:**
- Real Let's Encrypt issuance in the default run.
- Testing on the metal machine automatically; it is slow to reset and has no console.

## Decisions

Open: where the unattended run executes.

1. **Locally, on a schedule** (a systemd timer or cron on the development host calling `devcontainer exec ... invoke test-lab`). Has KVM and the vault password already. Depends on that machine being on.
2. **In CI with a lab-only vault.** Give `group_vars/testlab/` its own vault id and password, store that password as a repository secret, and run on a runner with `/dev/kvm`. Keeps production secrets out of CI, but adds a second vault id to every testlab file and a secret whose exposure only affects throwaway hosts. Check that `.gitleaks.toml` and `ansible.cfg` (`vault_id_match = true`) handle two ids.
3. **A rented Hetzner instance per run.** Real network and certbot; costs money per run and needs DNS for a test name. Best kept as an occasional, manually triggered complement.

## Risks / Trade-offs

- An unattended run that always fails at a known step (`notify_push:setup`) trains people to ignore it. Do not schedule it until `prove-site-playbook-end-to-end` is done, or make that one step a documented expected failure.
- A nested-virtualization runner is slow; budget the whole stack at tens of minutes.
