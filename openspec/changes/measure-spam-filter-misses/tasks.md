# Tasks

## 1. Decide

- [ ] 1.1 Choose collector or operator script (design.md) and record it; add the matching delta spec or reference the `monitoring` change, and remove `skip_specs` if this change gains a delta

## 2. Implement

- [ ] 2.1 Count messages new in `TrainSpam` and in `Spam` per period, with the score from `X-Spamd-Result`
- [ ] 2.2 Expose the result (metric and dashboard/alert, or script output)
- [ ] 2.3 Run `invoke lint` and `invoke test`

## 3. Verify

- [ ] 3.1 On the lab, file test messages into both folders and confirm the counts and scores match
- [ ] 3.2 Deploy to `carcosa` and confirm the first real reading against a manual count of one period
