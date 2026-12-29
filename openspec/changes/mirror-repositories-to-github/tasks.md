# Tasks

## 1. Implement

- [x] 1.1 Pin GitHub's host key in `roles/forgejo` (`forgejo_known_hosts`), and describe the mirrors in `doc/FORGEJO.adoc`
- [x] 1.2 In ansible-forgejo: `group_vars/production/mirrors.yml`, `roles/forgejo/tasks/mirror.yml`, the checks before and after, unit tests, and the instructions in `README.adoc`. The list of mirrors stays empty until 4.5
- [x] 1.3 `invoke lint` and `invoke test-static` pass here, `invoke lint test` in ansible-forgejo

## 2. Verify on the lab

- [x] 2.1 On `yuggoth`: a second run of `forgejo` changes nothing, and `ssh` with the pinned file and `StrictHostKeyChecking=yes` accepts GitHub's host key
- [x] 2.2 On `yuggoth`, with a second repository as the target: `--check` only reports the mirror; it pushes nothing before the target knows the key; afterwards a push to `main` arrives by itself, `renovate/x` does not, and a second run changes nothing
- [x] 2.3 On `yuggoth`: the run fails on a mirror that is not described or has other branches, and waits while a named branch is missing

## 3. Prepare

Nothing here changes what GitHub does. The tasks can be done in any order.

- [x] 3.1 (2026-12-29: it works, see `design.md`) Find out whether GitHub Pages publishes a branch while Actions are disabled, with a throwaway repository, and whether a push with a deploy key is enough to start it
- [x] 3.2 (2026-12-29: deployed; Forgejo was not restarted, its account can read the key but not change it, and GitHub's server is accepted with only this key trusted) Deploy `playbooks/forgejo.yml` to `carcosa`, after `--check`. Done when `/var/lib/forgejo/.ssh/known_hosts` holds the key and nothing was restarted
- [ ] 3.3 Merge the branch `mirror-to-github` in ansible-forgejo. Done when a run with the empty list of mirrors changes nothing
- [x] 3.4 (2026-12-29: drehtuer/ansible-github#103, a draft to merge only at 4.2; its dry run shows seven settings and no file) Prepare the change of ansible-github for this repository, without applying it (`move-ci-to-forgejo` 4.1 and 4.2). Done when its dry run shows the settings and writes no file
- [x] 3.5 (2026-12-29: Claude Code opens them with `git push`, tested on `carcosa`) Decide who opens pull requests in Forgejo for the work done with Claude Code, which has no account there (`design.md`, "Claude Code opens pull requests with `git push`")

## 4. Switch on, on carcosa

In one session and in this order. Task 4.6 is the point of no return.

- [ ] 4.1 Merge or close the open pull requests on GitHub, and bring `main` in Forgejo up to date. Done when `git merge-base --is-ancestor github/main forgejo/main` succeeds, and GitHub has no branch or tag that is still needed
- [ ] 4.2 Merge and apply the change of ansible-github from 3.4 (`-e github_only=ansible-drehtuer`, `--check` first), and remove the hosted Renovate app (`self-host-renovate` 4.1). From here on nothing is merged on GitHub
- [ ] 4.3 Remove `.github/workflows/` with a pull request in Forgejo (`move-ci-to-forgejo` 5.2), so that the first push starts no workflow on GitHub. The same pull request describes the new way to open one in `.claude/CLAUDE.adoc`, "Git workflow". Merging it also shows that a pull request opened by `git push` can be merged
- [ ] 4.4 Compare `main` again as in 4.1: neither ansible-github nor Renovate may have added a commit on GitHub since
- [ ] 4.5 In ansible-forgejo, describe the mirror of ansible-drehtuer, and run the playbook after `--check`. Done when it prints a public key
- [ ] 4.6 Add that key on GitHub as a deploy key with write access, and start the push. Done when GitHub shows the same commit on `main` as Forgejo, has `gh-pages` and no other branch, and the next run of ansible-forgejo prints no error
- [ ] 4.7 Set GitHub Pages to `gh-pages` `/` (`move-ci-to-forgejo` 4.3). Not earlier: the branch arrives with 4.6. In ansible-github, remove `pages: null` from the entry of ansible-drehtuer and run it again. It also requests a build, since the change alone publishes nothing. Done when a change to `doc/` shows on the site
- [ ] 4.8 Create a branch `renovate/*` in Forgejo. Done when it does not appear on GitHub within an hour
- [ ] 4.9 Switch on the schedules of Renovate and Sonar in ansible-forgejo (`self-host-renovate`, `move-ci-to-forgejo` 3.6)

## 5. Follow-up

- [ ] 5.1 Decide where to watch for a stale mirror (`design.md`, Risks), and open a change for it
