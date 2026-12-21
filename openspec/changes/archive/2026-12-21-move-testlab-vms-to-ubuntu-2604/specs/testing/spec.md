## ADDED Requirements

### Requirement: The default lab guest runs production's release
The default lab guest (`yuggoth`) SHALL be created from the cloud image of the Ubuntu release production runs, so a lab deploy rehearses what `carcosa` will do without an override. Only the upgrade rehearsal guest (`hastur`) SHALL run an older release.

#### Scenario: Resetting the default guest
- **WHEN** `vm.sh reset` runs without `LAB_VM_RELEASE`
- **THEN** `yuggoth` boots the same Ubuntu release as `carcosa`
