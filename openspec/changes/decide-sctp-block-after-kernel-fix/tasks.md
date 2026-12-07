# Tasks

## 1. Watch

- [ ] 1.1 Check `pro fix <CVE>` on `carcosa` or the Ubuntu CVE tracker for the nginx2root kernel CVE until a fixed kernel is published for the running release.
- [ ] 1.2 Confirm `carcosa` has rebooted into the fixed kernel (`uname -r` against the fixed version, `pro fix <CVE>` reports it fixed).

## 2. Decide

- [ ] 2.1 Decide whether `sctp` stays in `system.kernel_modules_disabled`; keep it unless something on a host needs SCTP.
- [ ] 2.2 If it stays: update the comment in `roles/system/defaults/main.yml` to say the kernel fix has shipped and the block is kept as attack-surface reduction.
- [ ] 2.3 If it goes: remove `sctp` from the role default and both inventories, remove the "SCTP is blocked by default" requirement from the `system` spec, run `invoke lint` and `invoke test-static`, deploy `playbooks/system.yml`, and confirm `modprobe -n -v sctp` no longer prints `install /bin/false`.
