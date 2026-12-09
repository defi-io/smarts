# Local CI

Run from the project root before pushing or merging:

```sh
bin/ci
```

This runs Ruby style checks, gem and JavaScript vulnerability audits, Brakeman,
and the test suite. A nonzero exit status means a check failed; review the final
summary. Install the project's Ruby version and gems first, and start PostgreSQL.
Security audits need internet access. Tests use the test database; ensure any
DATABASE_URL points to a dedicated test database before running.

The GitHub `CI` workflow is disabled in this repository's Actions settings.
Its YAML file is kept so it can be restored with:

```sh
gh workflow enable ci.yml
```

This setting applies only to this repository. It does not change other workflows
or automatically configure new repositories. Local checks run when you invoke
`bin/ci`; they are not automatically triggered by a push.

Smarts also needs Node.js and npm for its frontend dependencies.

## Merge after local CI passes

Use this command for PR merges from this machine:

```sh
bin/merge-pr 123
```

The default strategy is a merge commit. Use `--squash` or `--rebase` as a second
argument if desired. Requires authenticated GitHub CLI (`gh`) with merge access.

Commit and push all intended changes first, then check out the PR branch. The
working tree must be clean, including untracked files, and the branch must contain
the current PR base commit. The command checks that local HEAD equals the PR head,
runs `bin/ci`, rechecks the working tree and PR head/base, and asks GitHub to merge
only the checked head SHA. Any failed check stops the merge. If GitHub refuses the
merge, its error is returned; this command does not bypass repository protections.

`bin/merge-pr` is the local merge entry point. GitHub's web merge button and direct
`gh pr merge` calls do not run local CI; they are not intercepted. The repository's
`AGENTS.md` instructs coding agents to use this entry point for requested merges.
There is no background watcher and the computer must be on to run this command.

The helper neither creates a PR nor merges anything during installation. Commit
the helper, CI configuration, instructions and documentation before first use.
