## ADDED Requirements

### Requirement: Unfixed high-impact vulnerabilities are reported
When the updates collector is enabled, it SHALL also report open CVEs from Canonical's CVE OVAL feed that affect an installed package, marked with Ubuntu's priority and whether the CVE is in CISA's Known Exploited Vulnerabilities catalogue, and an alert SHALL fire only for those of priority high or critical or listed in that catalogue.

#### Scenario: Exploited CVE without a fix
- **GIVEN** an installed package affected by an open CVE that is in the KEV catalogue
- **WHEN** the collector has evaluated the feeds
- **THEN** the unfixed-vulnerability alert fires naming the CVE, whatever its Ubuntu priority

#### Scenario: Open low-priority CVE
- **WHEN** an installed package is affected only by open low or medium CVEs not in the catalogue
- **THEN** no alert fires

#### Scenario: Feed evaluation fails
- **WHEN** the CVE feed or the catalogue cannot be fetched or evaluated
- **THEN** no open-CVE result is reported as current and a failure alert covers it
