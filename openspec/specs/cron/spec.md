# cron Specification

## Purpose

Provide a running cron daemon on every host, on which other roles install their own scheduled jobs (for example the Nextcloud background job).

## Requirements

### Requirement: Cron installed and running
The role SHALL install the `cron` package and keep the `cron` service enabled and started.

#### Scenario: Fresh host
- **WHEN** the cron role runs on a host without cron
- **THEN** `cron` is installed, enabled at boot and running

#### Scenario: Service stopped by hand
- **GIVEN** `cron` was stopped
- **WHEN** the cron role runs
- **THEN** `cron` is running again

### Requirement: Jobs belong to their roles
The cron role SHALL NOT define scheduled jobs itself; each role that needs a cron job installs it, so the job lives with the service it maintains.

#### Scenario: Role adds a job
- **WHEN** a role such as `cloud` needs a periodic task
- **THEN** that role installs the job, and the cron role is unchanged
