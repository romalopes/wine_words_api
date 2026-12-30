# AGENTS.md — AI coding-agent rules (Wine Words API)

This Rails API enforces RuboCop (`rubocop-rails-omakase` + `rubocop-rspec`)
and RSpec. Every AI coding agent working in this repository must follow the
rules below.

## Rules

1. Follow `.rubocop.yml`.
2. Run RuboCop after Ruby changes: `bundle exec rubocop`.
3. Fix genuine offenses in the code you touch.
4. Never disable cops merely to make CI pass. If an exception is truly needed,
   use `# rubocop:disable Cop/Name -- reason` (the `-- reason` part is
   mandatory and should be rare).
5. Explain any change to `.rubocop.yml` in the commit/PR description.
6. Run the relevant RSpec tests: `bundle exec rspec <paths>`.
7. Run the full suite (`bundle exec rspec`) when shared functionality changes.
8. Avoid unrelated cleanup during feature development.
9. Do not mix massive formatting changes with functional changes.
10. Never run blind aggressive autocorrection (`rubocop -A`). Use `-a` (safe
    cops only), review the diff, then re-run the tests. `-A` is acceptable
    only when restricted to specific reviewed cops (`--only`).
11. Preserve application behavior unless explicitly asked to change it.
12. Report RuboCop results (offense counts) and test results
    (examples/failures) in your summary.
13. Keep this repository's RuboCop configuration separate from other projects;
    do not copy configs between projects.
14. Prefer improving code over weakening quality rules.
15. Do not change Ruby/Rails versions as part of lint work. (Exception:
    `.ruby-version` patches required to keep CI runners working.)

## Commands

| Task              | Command                                   |
| ----------------- | ----------------------------------------- |
| Lint              | `bundle exec rubocop`                     |
| Safe autocorrect  | `bundle exec rubocop -a`                  |
| Tests             | `bundle exec rspec`                       |
| Security (static) | `bin/brakeman --no-pager --no-exit-on-warn` |
| Security (gems)   | `bin/bundler-audit`                       |

## Test-suite notes for agents

- The suite has pre-existing failures unrelated to linting. When you run the
  full suite, separate pre-existing failures from anything your change caused;
  never "fix" failures by weakening specs.
- The suite is integration-first: `RSpec/MultipleExpectations` and
  `RSpec/ExampleLength` are intentionally excluded from `spec/` (see
  `.rubocop.yml` for the documented rationale).
