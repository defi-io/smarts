# Run the complete local checks with bin/ci. See docs/local-ci.md.

ENV["RUBOCOP_CACHE_ROOT"] ||= File.expand_path("../tmp/rubocop", __dir__)

CI.run do
  step "Dependencies", "bundle check"
  step "Style: Ruby", "bin/rubocop"
  step "Security: Gem audit", "bin/bundler-audit"
  step "Security: Importmap vulnerability audit", "bin/importmap audit"
  step "Security: Brakeman code analysis", "bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error"
  step "JavaScript dependencies", "npm ci"
  step "Prepare test database", "RAILS_ENV=test bin/rails db:prepare"
  step "Tests", "RAILS_ENV=test bin/rails test"
  step "Tests: Seeds", "RAILS_ENV=test bin/rails db:seed:replant"
end
