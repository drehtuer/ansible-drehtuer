# Tasks

## 1. Implement

- [x] 1.1 Pin GitHub's host key in `roles/forgejo` (`forgejo_known_hosts`), and describe the mirrors in `doc/FORGEJO.adoc`
- [x] 1.2 In ansible-forgejo: `group_vars/production/mirrors.yml`, `roles/forgejo/tasks/mirror.yml`, the checks before and after, unit tests, and the instructions in `README.adoc`. The list of mirrors stays empty until 3.3
- [x] 1.3 `invoke lint` and `invoke test-static` pass here, `invoke lint test` in ansible-forgejo

## 2. Verify on the lab

- [x] 2.1 On `yuggoth`: a second run of `forgejo` changes nothing, and `ssh` with the pinned file and `StrictHostKeyChecking=yes` accepts GitHub's host key
- [x] 2.2 On `yuggoth`, with a second repository as the target: `--check` only reports the mirror; it pushes nothing before the target knows the key; afterwards a push to `main` arrives by itself, `renovate/x` does not, and a second run changes nothing
- [x] 2.3 On `yuggoth`: the run fails on a mirror that is not described or has other branches, and waits while a named branch is missing

## 3. Switch on, on carcosa

- [ ] 3.1 Merge or close the open pull requests on GitHub, and bring `main` in Forgejo up to date. Done when `git merge-base --is-ancestor github/main forgejo/main` succeeds, and GitHub has no branch or tag that is still needed
- [ ] 3.2 Deploy `playbooks/forgejo.yml`, after `--check`. Done when `/var/lib/forgejo/.ssh/known_hosts` holds the key and nothing was restarted
- [ ] 3.3 In ansible-forgejo, describe the mirror of ansible-drehtuer, and run the playbook after `--check`. Done when it prints a public key
- [ ] 3.4 With `move-ci-to-forgejo` 4.1: lift the protection of `main` on GitHub (ansible-github). Then add the key there as a deploy key with write access
- [ ] 3.5 Push to `main` in Forgejo. Done when GitHub shows the same commit on `main`, has `gh-pages` and no other branch, and the next run of ansible-forgejo prints no error
- [ ] 3.6 Create a branch `renovate/*` in Forgejo. Done when it does not appear on GitHub within an hour

## 4. Follow-up

- [ ] 4.1 Decide where to watch for a stale mirror (`design.md`, Risks), and open a change for it
