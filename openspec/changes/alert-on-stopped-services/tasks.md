# Tasks

## 1. Implement

- [x] 1.1 Add the unit list, `down_for` and the `services` collector to the role, its argument spec and every inventory copy of `monitoring`
- [x] 1.2 Add `ServiceNotRunning` and `ServicesCollectorStale`, with unit tests in `tests/alerts/services.test.yml`
- [x] 1.3 `invoke lint`, `invoke test-static`, `invoke test-alerts` and the role's molecule scenario pass

## 2. Verify

- [ ] 2.1 On `yuggoth`: nothing is pending at rest; a stopped unit, a disabled unit, a stopped container and a stopped runner each make `ServiceNotRunning` go pending, a restart clears it, and one left down fires after 10 minutes
- [ ] 2.2 On `carcosa`: deploy, every expected service is up, and no alert is pending
