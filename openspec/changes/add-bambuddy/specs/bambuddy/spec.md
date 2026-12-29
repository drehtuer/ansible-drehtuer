# Spec Delta

## Purpose

Let the owner upload, slice and start prints on the Bambu Lab A1 at home from a phone, through the WireGuard tunnel and without Bambu's cloud.

## ADDED Requirements

### Requirement: Pinned images of one release
The role SHALL run Bambuddy and its slicer as containers from images pinned by tag and digest, both of the same Bambuddy release (`X.Y.Z` and `bambuddy-X.Y.Z`). The role SHALL fail when the two differ. Both containers SHALL start again after a reboot or a crash.

#### Scenario: Only one pin is raised
- **WHEN** the role runs with images of two different releases
- **THEN** it fails before a container is changed

### Requirement: Served on the tunnel only
nginx SHALL serve `bambuddy.<domain>` for every entry in `http.domains` over TLS on the WireGuard tunnel addresses only, and Bambuddy's port SHALL be published on `127.0.0.1` only. The role SHALL fail before it changes anything when the tunnel is disabled or the names are missing from `dns.vpn.local_names`.

#### Scenario: Phone away from home
- **GIVEN** the phone is connected through WireGuard
- **WHEN** it opens `https://bambuddy.<domain>/`
- **THEN** the login page loads

#### Scenario: Client on the internet
- **WHEN** a client outside the tunnel requests `https://bambuddy.<domain>/`
- **THEN** it gets no answer from Bambuddy

### Requirement: Login exists before the vhost
The role SHALL create Bambuddy's administrator from a vaulted password and SHALL write the vhost only after Bambuddy reports its login as enabled. It SHALL NOT change an administrator that exists.

#### Scenario: First run
- **WHEN** the role runs on a host without Bambuddy
- **THEN** the login is enabled before nginx serves the name

#### Scenario: Request without a login
- **WHEN** a WireGuard peer calls Bambuddy's API without signing in
- **THEN** it gets 401

#### Scenario: Password missing or too weak
- **WHEN** the administrator's password is empty or breaks Bambuddy's rules
- **THEN** the role fails with a message that says so, before anything is changed

#### Scenario: Login switched off
- **WHEN** the role runs while Bambuddy reports its login as disabled
- **THEN** it fails

#### Scenario: Password changed in the web interface
- **WHEN** the role runs again
- **THEN** the changed password still works and the run reports no change

### Requirement: The slicer is private to Bambuddy
The slicer has no login, so it SHALL publish no port and SHALL be attached only to an internal container network that it shares with Bambuddy.

#### Scenario: Access from the host's networks
- **WHEN** the containers run
- **THEN** `ss -ltn` shows no listener of the slicer, and no nginx vhost leads to it

#### Scenario: Slicing from Bambuddy
- **WHEN** the owner uploads an STL and slices it for the A1
- **THEN** Bambuddy gets a file it can print

### Requirement: Printing without the slicer
A file that is already sliced SHALL print while the slicer is stopped.

#### Scenario: Slicer stopped
- **WHEN** the owner uploads a sliced 3MF and starts it
- **THEN** the A1 prints it

### Requirement: Resource limits
Both containers SHALL have a memory limit without swap, and the slicer a CPU limit, set in the inventory dict `bambuddy`.

#### Scenario: Model that needs too much memory
- **WHEN** slicing exceeds the slicer's memory limit
- **THEN** no process outside the slicer's container is killed, and the slicer serves the next request

### Requirement: Least privilege
Bambuddy SHALL run as a system user of its own with every capability dropped except `NET_BIND_SERVICE`, without which its image does not start. The slicer SHALL run with every capability dropped. Both SHALL have `no-new-privileges`.

#### Scenario: The capability is removed as unneeded
- **WHEN** `NET_BIND_SERVICE` is missing
- **THEN** Bambuddy exits with "Operation not permitted" and the role fails while waiting for it

### Requirement: State and its backup
Bambuddy's data SHALL be in a host directory only its own user can read, because it holds the printer's access code. The backup SHALL include the backup files Bambuddy writes, not its live database.

#### Scenario: Container recreated
- **WHEN** the containers are removed and the role runs again
- **THEN** the login, the printer and the uploaded files are still there

#### Scenario: Restore
- **WHEN** a backup file from a snapshot is restored into a new instance
- **THEN** the printer and the login are there
