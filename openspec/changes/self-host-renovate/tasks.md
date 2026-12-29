# Tasks

## 1. Spikes

- [x] 1.1 In the pinned Renovate image, run `python3 -c 'import yaml'`, and decide how the script gets PyYAML if it is missing. Record the choice in `design.md`. Verify `uv run --script tests/check_pins.py --help` runs inside the chosen image.
- [x] 1.2 (On the lab, see "Lab results" in `design.md`: it reads `.github/renovate.json5` and finds the same dependencies. The updates were compared on `carcosa` on 2026-12-29, with the GitHub token: Artifact Keeper 1.13.5 and nothing else, the same as the hosted app.) Run Renovate with `platform: forgejo` and `dryRun: full` against this repository on the lab Forgejo. Verify that it reads `.github/renovate.json5` (its log names the file) and lists the same updates the hosted app proposes.

## 2. Checksum write mode in this repository

- [x] 2.1 Add `--write` to `tests/check_pins.py`. It reuses `UPSTREAM` and the pin discovery, replaces mismatching `checksum`/`checksums` values in place without reformatting the file, and exits non-zero for a pin with a checksum but no `UPSTREAM` entry. Verify by setting a wrong Prometheus checksum in a scratch copy and running `--write`: only those lines change, and `invoke check-pins` then passes.
- [x] 2.2 Add tests for the write mode next to the existing checks (fixtures with a pinned mapping, a missing upstream entry, and an already-correct file that `--write` leaves byte-identical). Verify `invoke test-static` passes.
- [x] 2.3 Document the checksum write mode in `doc/TESTING.adoc`. Verify `invoke docs` renders without warnings.

## 3. Renovate in ansible-forgejo

- [ ] 3.1 In ansible-forgejo:
  - create the `renovate` account, allowed to push only `renovate/*` and to open pull requests. `renovate/*` gets no rule. The catch-all rule from `move-ci-to-forgejo`, which leaves `renovate/*` out, stops the account creating other branches; verify that `renovate` pushing `x/y` is rejected;
  - add its Forgejo token and a read-only GitHub token as that repository's secrets.

  - set the rules from `design.md`: the catch-all rule that leaves out `renovate/*`, the merge whitelist on `main`, the tag protection, and write access for no account but the owner, `renovate` and `pages`;
  - create the label `dependencies` in each repository, since Renovate does not.

  Verify the account cannot push to `main` of this repository, merge a pull request or push a tag, and can force-push its own branch. (Done on the lab; still to do in ansible-forgejo.)
- [ ] 3.2 (on `carcosa` since 2026-12-28: a manual dry run with the GitHub token completes and names this repository. Still to do: the schedule, once the hosted app is gone) In ansible-forgejo, add the scheduled workflow with the Renovate image pinned by digest, and the global configuration:
  - `platform: forgejo`, the Forgejo API endpoint, and autodiscovery limited to the owner's repositories;
  - `allowedCommands: ['^uv run --script tests/check_pins\\.py --write$']`.

  `design.md` has the configuration that ran on the lab. Verify a manual dispatch completes with the GitHub token and without a Python constraint, and logs the repositories it processed.
- [ ] 3.3 Once `add-artifact-keeper` is live, set Maven `registryUrls` to the cache's `maven` virtual repository. Verify a Maven lookup in the Renovate log goes to `artifacts.<domain>`.

## 4. Switch over

- [ ] 4.1 In ansible-github, remove the hosted Renovate app from the mirror repositories. Verify that no new Renovate pull request appears on GitHub for a week.
- [ ] 4.2 Only after 4.1, in one pull request to `.github/renovate.json5`: add `postUpgradeTasks` for every pin with a checksum in this repository (`UPSTREAM` in `tests/check_pins.py` names them), and remove their "Update … by hand" `prBodyNotes`, keeping the KeeWeb note. The task runs `uv run --script tests/check_pins.py --write` with `executionMode: 'branch'`, `fileFilters` over `roles/**` and `inventories/**`, and `installTools` for `python` and `uv` (the rule is in `design.md`). Verify `invoke lint` passes and that Renovate's config validator accepts the file.
- [ ] 4.3 With 4.2, document in `doc/` (AsciiDoc) that Renovate runs self-hosted on Forgejo and fills in the checksums itself. Verify `invoke docs` renders without warnings.

## 5. Verification

- [ ] 5.1 On `carcosa`'s Forgejo, wait for (or provoke, by lowering a pin on a branch) a Renovate pull request for Prometheus or Nextcloud. Verify that:
  - its checksums already match upstream;
  - the *Pinned checksums* check and the other required checks pass;
  - the only Renovate pull request for it is on Forgejo.

  Run `invoke lint` on the merged result, and `invoke clean` afterwards.

## Workflow follow-up

- Archive this change once task 5.1 is verified on `carcosa`'s Forgejo.
