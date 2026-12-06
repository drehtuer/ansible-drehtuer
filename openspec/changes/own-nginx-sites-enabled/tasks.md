# Tasks

## 1. Decide

- [ ] 1.1 Choose the declaration mechanism from `design.md` and record it there.

## 2. Declare

- [ ] 2.1 Implement the declaration and declare every existing application vhost (`cloud`, `spam`, `mta-sts`, `fail2ban_ui`, `monitoring`, `valheim`, `analytics`).
- [ ] 2.2 Update `meta/argument_specs.yml` and every inventory copy the mechanism touches.

## 3. Guard and prune

- [ ] 3.1 After enabling vhosts, run `nginx -T` in the http role and fail when it reports `conflicting server name`.
- [ ] 3.2 Remove every `*.conf` in `sites-enabled` (and its `sites-available` file) that is neither the role's own nor declared; leave non-`.conf` files alone.
- [ ] 3.3 Remove the `status.conf` special case from `roles/monitoring`.
- [ ] 3.4 Run `invoke lint` and `invoke test-static`.

## 4. Verify

- [ ] 4.1 On the lab: add a throwaway site to `http.sites`, deploy, remove it, deploy again, and confirm both its files are gone and every application vhost still answers.
- [ ] 4.2 On the lab: create a second vhost claiming an existing name and confirm the http role fails on the conflict.
- [ ] 4.3 Run `invoke check-drift --playbook=playbooks/http.yml` against `carcosa` and confirm it would remove nothing, then deploy.
