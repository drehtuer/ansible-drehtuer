# Turn Nextcloud's nightly integrity check back on

## Why

`cloud.nextcloud.integrity_check_scheduled` is `false`, so `integrity.check.scheduled` is off and nothing checks the installation's code integrity automatically. It was turned off because Nextcloud 35's `CheckCodeIntegrityJob` hung every night on `carcosa` (35.0.3, PHP 8.5): each run spun one core at 100 % and never finished, and since a daily job is due again 24 hours after it starts, every night added another stuck process. A check that never runs hides the tampering it exists to catch, so it should come back as soon as Nextcloud fixes the hang.

## What Changes

- Get the hang reported upstream with the one fact a bug report still lacks: the PHP line the job loops on.
- Retest on each Nextcloud update; when a run finishes, set `cloud.nextcloud.integrity_check_scheduled` back to `true` in the role default and the three cloud inventories, and update the comments in `roles/cloud/defaults/main.yml` and `roles/cloud/templates/integrity.config.php.j2`.

What is already established, so it need not be found again:

- The job's `oc_jobs` row keeps its reservation and never records a finish. strace sees no system call for seconds at a time and perf puts the time in PHP's interpreter: it loops in PHP code, not waiting on disk, database, network or mail. No SMTP connection reaches Postfix during the night runs.
- Every part of the job run by hand finishes under the same PHP 8.5: the check itself (~14 s), comparison and summary, the notification, the email built and sent through Nextcloud's real send code to a null transport, and the whole job through the real job runner (~5 s). It hangs only inside the nightly `cron.php` run, where it follows nine other daily jobs in the same process.
- Nextcloud issue #65670 is the same job but a different, fixed failure; nothing upstream describes this hang yet.

How to get the backtrace: re-enable the job on a lab guest, let the night's run hang, then take a PHP-level backtrace of the hung process, either with gdb plus the PHP debug symbols from debuginfod, or with a `pcntl` alarm handler that prints `debug_backtrace()` (how the hand runs were watched). If the lab does not reproduce it, the same can be done on `carcosa` for one night, stopping the process afterwards.

Until it is back on, run the check by hand now and then (admin overview *Rescan*, or `occ integrity:check-core` and `occ integrity:check-app --all`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `cloud`: the scheduled integrity check becomes on by default.

## Impact

- `roles/cloud/defaults/main.yml`, `roles/cloud/templates/integrity.config.php.j2` (comments), `inventories/group_vars/production/cloud.yml`, `inventories/group_vars/testlab/cloud.yml`, `inventories/test/group_vars/all/cloud.yml`.
- Risk: if the hang is not actually fixed, stuck `cron.php` processes accumulate one per night again. Watch CPU and `ps -u www-data` for the first nights after re-enabling.
