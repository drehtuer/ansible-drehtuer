# Tasks

## 1. Write

- [x] 1.1 Decide between a new `doc/HOST-SETUP.adoc` and a section of `doc/environment-setup.adoc`: a page of its own, since the other one is about the workstation.
- [x] 1.2 Write the base OS, disk layout and bootstrap access sections.
- [x] 1.3 Write the network and DNS delegation sections, including the zone-before-console and resolve-before-certificate orderings.
- [x] 1.4 List the outside accounts and the vaulted variable each one feeds.
- [x] 1.5 Add the page to the navigation and `README.adoc`; run `invoke lint` and `invoke docs`.

## 2. Verify

- [x] 2.1 Walk a pristine lab guest from first boot to a successful `site.yml` run using only this page, and correct whatever was missing.
