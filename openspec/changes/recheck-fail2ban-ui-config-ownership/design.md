## Context

fail2ban reads its configuration in a fixed order (`configreader.py`): `jail.conf`, then `jail.d/*.conf` sorted, then `jail.local`, then `jail.d/*.local` sorted, later files overriding earlier ones. `roles/fail2ban` templates `jail.local`; the UI, mounting `/etc/fail2ban` read-write, writes its Global Settings into `jail.local`'s `[DEFAULT]` section.

## Goals / Non-Goals

**Goals:**
- One authoritative source for fail2ban's configuration (the inventory), without the UI silently losing or silently ignoring edits.

**Non-Goals:**
- Making the UI a configuration editor for jails; jails are changed in `fail2ban.jails`.

## Decisions

- **Keep the status quo until upstream offers a file target or read-only mode.** The UI is read-plus-ban; its config edits are reverted at the next role run and show as drift until then.
- **Rejected: move the role to `jail.d/zz-ansible.local`.** Pointing the template at `/etc/fail2ban/jail.d/zz-ansible.local` (with `state: absent` on the old `jail.local`; the `zz-` prefix keeps it last in the sorted glob) would make the role win every key it sets, immediately, while leaving the UI usable for anything the role does not set. The template itself would not change, only its `dest`. Rejected because it trades one silent failure for another: today a UI edit applies and is reverted later; afterwards it would never apply at all, and the UI would still *display* its own `jail.local` values rather than the effective ones.
- **Rejected outright: `JAIL_AUTOMIGRATION=true`.** It is the only upstream setting that moves the UI's writes (into `jail.d/*.local`), upstream documents it as experimental and advises migrating manually on production, and it would put the UI's file *above* the role's, inverting which system is authoritative. There is no read-only mode and no other write restriction in the image's configuration reference as of v1.6.1.

## Risks / Trade-offs

- [Operator edits in the UI] -> appear to work and are reverted at the next run; the specs and the role's argument_specs say so, which is the only mitigation until upstream changes.
- [New UI write paths] -> each release can add settings written into `jail.local` (per-jail `ignoreip` in v1.6.1); checking release notes at every bump is the only way to notice.
