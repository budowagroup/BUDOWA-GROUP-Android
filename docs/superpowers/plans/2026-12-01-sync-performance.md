# Faster production synchronization implementation plan
> Use existing code and automated tests; execute in this session.
**Goal:** Faster data loads, background refresh, exact data/colors.
**Architecture:** Opt-in bulk reading + embedded health/employee page; client paging and session memory snapshots. Existing authorization and write checks unchanged.
**Tech stack:** Flutter/Dart, Apps Script JavaScript, GitHub Actions.
**Spec:** docs/superpowers/specs/2026-12-01-sync-performance-design.md
- [x] Add failing backend contract tests; run Node; implement and rerun all five backend test suites.
- [x] Deploy only production API existing URL; confirm version 9.
- [ ] Add Dart paging/sync gate tests: new rows beyond 500, empty tables, old API, invalid metadata and stale response.
- [ ] Implement client paging and sync gate; integrate session cache, status, timer and lifecycle; preserve controls and authorization.
- [ ] Parallelize bounded reference reads and UI form preparation; retain original row and permission checks.
- [ ] Release build using exact existing OAuth signing key, verify real APK certificate, version and archive; run Flutter analyze/test in CI.
