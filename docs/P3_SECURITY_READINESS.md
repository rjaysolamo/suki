# P3 — Security regression and production readiness

This checklist tracks automated regression coverage and the controls that still require a human reviewer or access to the real production environment. A green GitHub Actions run is not a penetration test or production sign-off.

## Automated controls added by this workstream

- [x] Run the existing MariaDB-backed `pilot` integration suite in GitHub Actions instead of leaving its ignored test unexecuted.
- [x] Cover customer-to-customer private product-request photo isolation, unauthenticated denial, owner access, and explicit administrator access.
- [x] Cover order-evidence upload, owner access, customer-to-customer denial, and unauthenticated denial.
- [x] Add a locked Rust dependency audit with `cargo audit --deny warnings`.
- [x] Add Trivy filesystem configuration/dependency scanning and backend image scanning for HIGH/CRITICAL findings.
- [x] Add a MariaDB 11.8 backup/restore integration test using a synthetic record and a separate empty restore database.
- [x] Keep GitHub Actions workflow permissions read-only by default; scope GHCR package write permission to the release publish job.

The existing `full_order_and_authorization` MariaDB integration scenario also exercises customer/vendor/courier/admin role boundaries, order ownership, payment submission and verification, duplicate references, session rotation/revocation, WebSocket access, tracking, rate limits, and audit/integrity behavior. The new private-media assertions extend that existing scenario. Run it with:

```sh
TEST_DATABASE_URL=mysql://suki:runner-test@127.0.0.1:3306/suki_test \
  cargo test -p suki-backend --test pilot --locked -- --ignored --test-threads=1
```

Use only a disposable MariaDB database whose name ends in `_test`. The test migrates that database and creates synthetic records.

## Required CI checks before merge

- [ ] Rust formatting: `cargo fmt --all -- --check`
- [ ] Workspace compilation: `cargo check --workspace --locked`
- [ ] Clippy: `cargo clippy --workspace --all-targets --locked -- -D warnings`
- [ ] Workspace tests: `cargo test --workspace --locked`
- [ ] MariaDB security integration: `cargo test -p suki-backend --test pilot --locked -- --ignored --test-threads=1`
- [ ] GitHub Actions lint job passes.
- [ ] `cargo audit --deny warnings` passes; review every advisory and document any accepted exception.
- [ ] Trivy filesystem and image scans pass; review HIGH/CRITICAL findings and confirm the scan used the exact release candidate image.
- [ ] MariaDB backup/restore integration passes.
- [ ] Android and iOS builds pass for the supported targets.

## GitHub repository settings — human verification required

The repository connection used for this review cannot read the branch-protection endpoint (GitHub returned HTTP 403), so branch protection and required-review settings are **not verified** by this pull request.

A repository administrator must open **Settings → Branches** (and Rulesets, if used) and verify the rule for `main`:

- [ ] Require a pull request before merging.
- [ ] Require at least one approval from an independent reviewer; the author cannot approve their own PR.
- [ ] Dismiss stale approvals when new commits are pushed.
- [ ] Require approval of the most recent reviewable push, where supported.
- [ ] Require all intended CI status checks, including Rust validation, native builds, dependency audit, repository/container scan, and backup/restore integration.
- [ ] Require branches to be up to date before merging, if compatible with the team's workflow.
- [ ] Block force pushes and branch deletion.
- [ ] Restrict bypass permissions to explicitly approved administrators or automation.
- [ ] Confirm administrators are not silently exempt from the protections unless that exception is intentional and documented.

Record a screenshot or exported settings evidence in the release record. Do not infer protection from a green Actions run.

## Independent security review

- [ ] Obtain review from a security engineer who did not author this change.
- [ ] Review authorization checks at every route and object access path, including REST, nested resources, WebSockets, exports, and private media.
- [ ] Review GCash payment submission, verification, refunds, duplicate/replay handling, and race-sensitive order transitions.
- [ ] Review session issuance, refresh rotation, revocation, cookie attributes, CSRF/origin controls, and account-status changes.
- [ ] Review private media bucket policy, object-key handling, cache headers, and failure behavior.
- [ ] Review backup encryption, restore, key custody, retention, and disaster recovery.
- [ ] Review GitHub Actions permissions, third-party action pinning, release provenance, and registry access.

## Penetration testing

A qualified independent tester must conduct an authorized assessment against a staging environment using synthetic data. Do not test production customer accounts or real payment flows without a separately approved scope.

- [ ] Define scope, test window, source IPs, contacts, stop conditions, and written authorization.
- [ ] Test horizontal and vertical privilege escalation across customer, vendor, courier, and admin roles.
- [ ] Test IDOR/BOLA on orders, addresses, messages, customer requests, private photos, order evidence, payment records, and tracking.
- [ ] Test session theft/replay, refresh-token reuse, logout/revocation, CSRF, Origin validation, and WebSocket authorization.
- [ ] Test payment tampering, duplicate references, amount mismatch, concurrent verification, refund replay, and unauthorized payment review.
- [ ] Test upload validation, oversized payloads, path traversal, private-bucket exposure, cache behavior, and object-key guessing.
- [ ] Test rate limits, resource exhaustion, malformed requests, dependency exposure, and deployment misconfiguration.
- [ ] Deliver a written report with severity, reproduction evidence, remediation, retest results, and accepted residual risks.

## Production deployment checklist

### Identity, application, and payments

- [ ] Confirm production admin allowlist, bootstrap account removal/rotation, and MFA or equivalent strong operator access controls.
- [ ] Verify production cookies are Secure, HttpOnly, and SameSite as intended; enforce HTTPS and exact application Origin.
- [ ] Verify customer, vendor, assigned courier, unassigned courier, and administrator access with separate test accounts.
- [ ] Verify only explicitly authorized administrators can approve GCash payments; confirm courier payment permissions match the documented business policy.
- [ ] Confirm payment evidence does not mark orders paid before manual verification and that evidence is never exposed through customer-facing APIs.
- [ ] Run end-to-end payment/refund procedures with provider-approved test accounts, never real customer funds during security validation.

### Data, media, and backups

- [ ] Restrict MariaDB to private application-network access; remove public database ingress.
- [ ] Use separate migration and runtime database accounts with least-privilege grants. Current startup migration behavior means this separation must be implemented and verified before claiming it.
- [ ] Confirm private R2 bucket has no public access policy or public custom domain; test denied access without an authenticated API session.
- [ ] Confirm public product/avatar media and private customer/evidence media use separate buckets and policies.
- [ ] Encrypt backups before off-host storage; verify age encryption/decryption and private-key custody under the database/backup security workstream.
- [ ] Restore a recent encrypted backup into an isolated environment and verify schema, row counts, payment/order consistency, and media recovery.
- [ ] Record recovery point objective (RPO), recovery time objective (RTO), retention, and restore owner.

### Infrastructure and operations

- [ ] Verify production container runs as non-root, filesystem permissions are least-privilege, and persistent volumes survive container replacement.
- [ ] Verify TLS certificate issuance/renewal, reverse-proxy headers, WebSocket upgrades, firewall rules, and host loopback-only API publishing.
- [ ] Confirm secrets are not present in repository history, image layers, build arguments, logs, or CI artifacts.
- [ ] Confirm vulnerability scan of the exact immutable release image and review SBOM/provenance artifacts.
- [ ] Configure monitoring and alerts for API errors, authentication abuse, database health, payment review backlog, backup failures, storage failures, and certificate renewal.
- [ ] Test deployment rollback using the previously deployed immutable image digest and a documented database recovery procedure.
- [ ] Confirm incident response contacts, credential/key revocation, evidence preservation, and customer notification procedures.

## Completion criteria

P3 remains **in progress** until all automated checks pass, repository protection settings are independently verified, the independent security review and authorized penetration test are complete, and the production deployment checklist is evidenced. Items requiring production access or external reviewers must not be marked complete based on code changes alone.
