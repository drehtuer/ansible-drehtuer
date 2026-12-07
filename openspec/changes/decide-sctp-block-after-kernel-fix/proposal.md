# Decide whether sctp stays blocked once the nginx2root kernel fix ships

## Why

nginx2root is five nginx CVEs plus a separate kernel bug: a local privilege escalation in the kernel's SCTP code, which turns code execution as the nginx worker into root. Ubuntu fixed the nginx half (USN-9159-1, `1.24.0-2ubuntu7.20`); the kernel half had no fix when `system.kernel_modules_disabled` started blocking `sctp` on all hosts. Once Ubuntu publishes the kernel fix, the block is no longer the only mitigation, and whether to keep it should be a recorded decision rather than an accident.

## What Changes

- Watch for the kernel CVE fix, and confirm that the hosts have rebooted into the fixed kernel.
- Decide whether `sctp` stays in `system.kernel_modules_disabled`. The default is to keep it blocked: nothing here uses SCTP, and an unused protocol is attack surface either way. Drop it from the list only if something on a host starts to need SCTP.
- If it is dropped, remove it from the role default (`roles/system/defaults/main.yml`), `inventories/group_vars/testlab/system.yml` and `inventories/test/group_vars/all/system.yml`, and update the `system` spec.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None (unless the decision is to unblock `sctp`, in which case the `system` requirement "SCTP is blocked by default" is removed then).

## Impact

- No code change if the default decision holds.
- Commands: `pro fix <CVE>` on the host, or the Ubuntu CVE tracker; `uname -r` against the fixed kernel version; `modprobe -n -v sctp` prints `install /bin/false` while the block is in effect.
- Kernel fixes may land in `-updates` before `-security`; `roles/apt` allows both, so the fix installs and reboots unattended at 04:00.
