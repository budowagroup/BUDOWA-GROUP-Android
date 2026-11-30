# BUDOWA GROUP — Android production 1.0.0+19

Production edition for the original work-hours/payroll and finance/purchasing Google Sheets. The existing TEST branch and deployment remain separate.

- The owner and three approved administrators can create/update records when production writes are enabled. Admins must confirm a personal PIN.
- Nine tab views, reference dropdowns, filters, staged work hours and protected formulas are retained. Calculated reports are read-only.
- The owner can view audit history (author, time, before/after values). No delete operation is exposed.
- The production app fails closed if the API environment, version or both original workbook fingerprints do not match. The original IDs are not published in this repository.
- Backend tests run solely against simulated data, never live sheets. The live Apps Script editor diagnostic reads one row per tab without modifications.
- See [production rollout and recovery](backend/DEPLOY.md). A successful build is not proof of mobile sign-in or a real production write.

The Android build uses the same stable signing certificate and OAuth client as TEST; the production URL is independent. The main and TEST branches are not overwritten.
