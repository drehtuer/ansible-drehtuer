# Tasks

## 1. Implement

- [x] 1.1 Add the block for `git` to `sshd_config`, with a check in the role's molecule scenario
- [x] 1.2 Switch SSH on in `app.ini` and give `git` a login shell
- [x] 1.3 Describe it in `doc/FORGEJO.adoc` and check it in `lab.sh verify`
- [x] 1.4 `invoke lint`, `invoke test-static` and the `sshd` molecule scenario pass

## 2. Verify

- [x] 2.1 On `yuggoth`: with a key stored in Forgejo, clone and push through the tunnel address; the same key is refused on another address, gets no shell, and no longer works once removed from Forgejo; a normal login still works
- [ ] 2.2 (deployed on 2026-12-29: clone and `git push --dry-run` work through the tunnel, reading a repository does over IPv4 and IPv6, `git` is refused on both public addresses, and a normal login still works. Still to do: a real push) On `carcosa`: `--check`, then deploy `sshd` and `forgejo` with a second session open; clone and push from a WireGuard peer, and check that `git` is refused on the public address
