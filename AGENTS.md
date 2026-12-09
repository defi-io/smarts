# Repository instructions

## Pull request merges

- Use `bin/merge-pr <PR_NUMBER>` for every requested PR merge in this repository.
  It runs the local `bin/ci` checks and only then requests the merge.
- Do not call `gh pr merge` directly, enable auto-merge, or bypass a failed check.
- Commit and push the intended changes first. Check out the PR head and update it
  with the latest base branch before running the command. Keep the working tree
  clean, including untracked files.
- If CI fails, fix the failure within the authorized scope or report the blocker;
  do not weaken checks or ignore advisories to make the merge pass.
- GitHub-hosted CI is disabled. See `docs/local-ci.md` for local usage.
