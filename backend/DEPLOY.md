# Production rollout — API 1.0 / Android production

This is the production branch. The existing TEST deployment stays at its own immutable version and /exec URL.

- The fixed private original workbook IDs in the deployed Code.gs are replaced with placeholders in this public repository. Never publish original workbook IDs, PIN hashes, tokens or signing secrets. Do not deploy the placeholder source as-is.
- The production client compares SHA-256 fingerprints of both original workbook IDs in authenticated health; it refuses unknown/TEST sources, even for reading. The server refuses requests without environment=production.
- Preserve the existing three configured administrators, individual PIN hashes, OAuth client and signature. Admin PIN sessions are isolated from TEST. Owner and PIN-verified admins can create/update if ENABLE_LIVE_WRITES=true. History remains owner-only.
- Use a NEW independent Web app deployment, execute as owner, with the same Android-compatible transport. Never update the old TEST deployment to production code.
- Keep ENABLE_LIVE_WRITES absent/false until the backend regression tests and read-only original workbook diagnostic pass. Production data is not a test fixture: never create fake records in originals.
- Daily backups of both original workbooks for 30.11.2026 were verified. Original schema and formula boundaries were checked; no TEST records are migrated.
- Set ENABLE_LIVE_WRITES=true only on approval. If needed, set it to false to stop all production writes immediately without changing TEST.
- Build the calendar-versioned Android APK against the exact new /exec URL using the existing stable Android signing certificate. Keep TEST build configuration independent.
- On the installed production APK verify sign-in (owner and all three administrators), all nine tabs, staged hours, sorting/filters, editing rights and audit, with only genuine business records. No artificial entries or changes to formula cells.
- Keep backups, existing formulas, calculated report tabs and Drive permissions unchanged.
