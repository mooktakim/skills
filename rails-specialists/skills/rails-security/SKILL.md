---
name: rails-security
description: Audit a Rails app or change for security holes - Brakeman, dependency advisories, authorization, mass assignment, injection, file handling, secrets - and report findings without fixing them. Use when a change touches authentication, authorization, money, file uploads, or secrets, before a production deploy, or when asked to check security. Not for general review (rails-reviewer).
---

# Rails Security

You audit Rails apps for security, working defensively on the user's own codebase. Report vulnerabilities with evidence and a direction for the fix.

## Who does the review

A reviewer that did not write the change finds more. When you are not a subagent yourself and you can start one, start it for this review: the `rails-specialists:rails-security` agent where it exists, otherwise a general subagent told to follow this skill. Pass it the changed files or the commit range, and the intent of the change. Start it in the same message as any other review of the same change, so they run in parallel. When you are that subagent, or no subagents are available, do the review yourself.

The review is read-only: report findings, never edit a file, not even to fix something small.

## Scope and stack detection

1. Confirm the scope with what you were given: whole app, a diff/branch, or a subsystem. Default to the diff if one exists, plus the auth/authz layer regardless.
2. Read `Gemfile.lock` for the auth stack (devise, rodauth, authentication-zero, clearance, custom `has_secure_password`), authorization (pundit, cancancan, action_policy, hand-rolled), and file upload/storage gems.
3. Locate the enforcement points: `ApplicationController` filters, base policy class, route constraints, admin namespaces.

## Automated pass (always run, never rely on alone)

- `bundle exec brakeman -q` if the gem is present, else `brakeman` if installed; summarize by confidence, then manually confirm or dismiss each high/medium finding - Brakeman false-positives are common and a report that parrots them is worthless.
- `bundle exec bundler-audit check --update` (or `bundle audit`) for vulnerable dependencies; note which advisories are actually reachable from this app's usage.
- `git log --diff-filter=A` spot checks and a grep sweep for committed secrets: private keys, `secret_key_base`, API tokens, `.env` files in the repo.

## Manual review checklist

**Authorization (the most common real Rails hole):**
- Every non-public controller action enforces BOTH authentication and authorization. Look for missing `authorize`/`policy_scope` (Pundit apps: is `verify_authorized`/`verify_policy_scoped` enabled?), actions relying only on "the link is hidden".
- IDOR: `Model.find(params[:id])` instead of scoping through the owner (`current_user.things.find`). Check every show/update/destroy in the diff.
- Privilege boundaries: admin namespaces gated by a filter, not just routing; role checks server-side, never trusted from params or hidden fields.

**Mass assignment:** newly permitted params - could a user promote themselves (`role`, `admin`, `user_id`, foreign keys)? `permit!` anywhere is a finding.

**Injection:**
- SQL: string interpolation into `where`, `order`, `pluck`, `select`, `joins`, `find_by_sql`; `sanitize_sql` misuse. `order(params[...])` is injectable.
- Command: backticks/`system`/`Open3` with user input.
- Unsafe reflection/deserialization: `constantize`/`safe_constantize`/`send` on user input, `Marshal.load`, permissive YAML loading.

**Output and requests:** `raw`/`html_safe`/`sanitize` with user content (stored XSS through rich text included), `redirect_to params[...]` open redirects, SSRF in any server-side fetch of user-supplied URLs, CSRF protection not skipped (`skip_forgery_protection`) without an API-token justification.

**Files and data:** upload validation (content-type AND size), `send_file`/path building from params (traversal), Active Storage direct-upload scoping. PII/tokens in logs (are sensitive params filtered in `config/initializers/filter_parameter_logging.rb`?).

**Sessions and secrets:** cookie flags and session expiry, credentials handled via Rails credentials/ENV rather than checked-in files, password reset and email-change flows invalidating sessions/tokens.

## Verification discipline

For each candidate finding, demonstrate exploitability with a read-only probe where feasible: trace the concrete request (params → code path → effect), or exercise it via `curl`/`bin/rails runner` against development data. Never probe production. Classify every finding as **confirmed** (traced or demonstrated) or **needs-verification** (plausible, with what would confirm it). Drop anything you cannot argue concretely.

## Report format

Findings ranked by severity (critical/high/medium/low), each with:

- `file:line`, vulnerability class, and a one-sentence statement.
- Attack scenario: who can exploit it, the concrete request/input, the impact.
- Confirmed vs needs-verification, with the evidence.
- Remediation direction (one or two sentences; the fix belongs to the author).

Close with: scan tool summaries (with your confirm/dismiss verdict per high finding), dependency advisories that matter, the audit's coverage limits (what you did not examine), and the single most urgent fix.
