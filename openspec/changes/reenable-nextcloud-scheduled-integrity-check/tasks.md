# Tasks

## 1. Capture the hang

- [ ] 1.1 On a lab guest running the pinned Nextcloud on PHP 8.5, set `integrity.check.scheduled` to `true` (temporarily, e.g. via the lab inventory) and let the nightly `cron.php` run hang
- [ ] 1.2 Take a PHP-level backtrace of the hung process (gdb with PHP debug symbols from debuginfod, or a `pcntl` alarm handler printing `debug_backtrace()`), then stop the process
- [ ] 1.3 Report it upstream (nextcloud/server) with the backtrace and the facts in the proposal; link the issue here

## 2. Watch for a fix

- [ ] 2.1 On each Nextcloud release the pin moves to, re-run 1.1 on a lab guest and check whether the night's run finishes

## 3. Re-enable

- [ ] 3.1 Set `cloud.nextcloud.integrity_check_scheduled: true` in the role default and the three cloud inventories; update the comments in `defaults/main.yml`, `integrity.config.php.j2` and the inventories
- [ ] 3.2 Run `invoke lint`

## 4. Verify

- [ ] 4.1 Deploy to `carcosa`; `occ config:system:get integrity.check.scheduled` reads `true`
- [ ] 4.2 After the next nights, the job's `oc_jobs` row records a finished run, no `cron.php` process outlives its night, and CPU is back to idle levels
