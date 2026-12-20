# Spec Delta

## ADDED Requirements

### Requirement: Hosted packages are backed up, the cache is not
Where Artifact Keeper runs, `backup.paths` SHALL include the storage of its hosted repositories and `backup.excludes` SHALL exclude the storage of its remote repositories. Its database SHALL be dumped with the other PostgreSQL databases before the snapshot.

#### Scenario: Restoring an own package
- **WHEN** a hosted package is lost and the latest snapshot is restored
- **THEN** the package and its metadata are back, from the storage path and the database dump

#### Scenario: Cache growth
- **WHEN** the proxy cache grows by many gigabytes
- **THEN** the snapshot size does not grow with it
