# Tasks

## 1. Verify

- [x] 1.1 The *Shell* job of `.github/workflows/lint.yml` passes on `main` (`gh run list --branch main --workflow lint.yml`).
- [x] 1.2 Both jobs of `.github/workflows/security.yml` pass on a push to `main` (`gh run list --branch main --workflow security.yml`).
- [x] 1.3 The weekly scheduled run of `security.yml` passes (`gh run list --workflow security.yml --event schedule`).
- [x] 1.4 Archive this change.
