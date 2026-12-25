# Design

## Context

See `proposal.md` for why. Today:
- The checks are `.github/workflows/{lint,test,security,sonar,docs}.yml`, all running in the shared `ansible` image pinned by digest. They share a local composite action, `.github/actions/toolchain`.
- `claude-review.yml` and `dependency-review.yml` are written by ansible-github. `dependency-review.yml` cannot run on Forgejo and goes with this change; the OSV-Scanner check from `add-pr-security-checks` stays.
- `tasks.py` (`workflow_lint_cmds()`) runs `actionlint` and `zizmor --offline .` without paths. `.githooks/pre-commit` triggers them on `.github/workflows/*`, `.github/actions/*`, `.github/actionlint.yaml` and `.pre-commit-config.yaml`. `.github/actionlint.yaml` declares the one extra runner label, `ubuntu-26.04`.
- Renovate moves the build image digest in `.devcontainer/Dockerfile` and in every workflow's `container:` in one pull request.

This change depends on `add-forgejo` (server, OIDC, and the confirmed protected-file and fork-secret behaviour), `add-forgejo-runners` (labels `build` and `claude`, rootless Podman) and `add-pr-security-checks`.

**Spec ordering:** the MODIFIED blocks for "Linting runs in three places" in `specs/tooling-and-ci/spec.md` are written against that requirement as `add-pr-security-checks` leaves it (with `lint-security` and its second scenario). Archive `add-pr-security-checks` first. If the order ever flips, re-derive those blocks from the main spec before archiving.

## Goals / Non-Goals

**Goals:**
- Every check that gates `main` runs on Forgejo, on our runners, before a merge.
- An agent with push rights cannot get a secret, weaken a gate unnoticed, or run code on a runner with secrets.
- The GitHub mirror stays a passive copy, and the documentation site stays on GitHub Pages.

**Non-Goals:**
- Running Renovate (`self-host-renovate`).
- Changing what the checks check; they move unchanged.
- The agent task workflows themselves. They live in ansible-forgejo; this change only fixes what they may push.

## Decisions

### Workflow files: this repository's checks stay here, secret-holding workflows live in ansible-forgejo

`lint`, `test`, `security`, `sonar` and the pull request security job move to `.forgejo/workflows/` in this repository. The reason is the image-digest rule ("One container for development and CI"): Renovate has to move the digest in `.devcontainer/Dockerfile` and in every `container:` together, and a workflow written from another repository would split that pin across two repositories.

The workflows that need valuable secrets live in ansible-forgejo: the Claude review, agent tasks, release publishing to GitHub, and documentation publishing. ansible-forgejo writes no file into this repository.

*Alternative considered:* ansible-forgejo writes every workflow file, as ansible-github writes `claude-review.yml`. That would self-heal drift, but it breaks the digest rule. The protected file patterns and the gate-integrity check cover drift instead.

### Forgejo specifics in the workflows

- `runs-on: build` instead of `ubuntu-26.04`. The molecule jobs use `runs-on: molecule`. `.github/actionlint.yaml` declares `build`, `claude`, `llm-local` and `molecule`.
- `uses: ./.github/actions/toolchain` keeps working: the path is relative to the checkout. The `# zizmor: ignore[self-repository]` comments stay, as long as actionlint still cannot parse the `$/` form.
- Forgejo reads `.forgejo/workflows/` and ignores `.github/workflows/` once the former exists. Confirmed on the lab (task 1.2): with a `push` workflow in each, only the one under `.forgejo/` ran.
- Forgejo-only keys (`enable-openid-connect`) are not needed by any workflow here. If one ever is, actionlint will reject the key and the workflow needs a scoped exception with its reason.
- `actionlint` gets `.forgejo/workflows/*.yml` as explicit arguments. `zizmor --offline` gets `.forgejo/workflows .github/actions .pre-commit-config.yaml`. The hook's trigger list gains `.forgejo/workflows/*`.

### Molecule in CI: a second runner, only for molecule

The molecule scenarios use the Docker driver with systemd-enabled, privileged containers. The `build` runner has no Docker socket and runs its jobs unprivileged (`add-forgejo-runners`).

**Decision (the owner's, 2026-12-25): a second runner on `carcosa`, under an account of its own, whose job containers are privileged and which serves only the label `molecule`.** The job starts its own Podman service inside the job container and points the Docker driver at it with `DOCKER_HOST`, so `molecule.yml` and the Dev Container stay unchanged. The first runner stays as it is: unprivileged, with no engine socket in any job.

"Privileged" means root inside that account's user namespace, not on the host.

**Measured on the lab (`hastur`, Podman 5.7):**

- *An unprivileged job container does not work.* Starting any container inside it fails with "crun: mount `proc` to `proc`: Operation not permitted": the kernel refuses a new `/proc` in a user namespace whose own `/proc` is partly masked, which is what makes a job container unprivileged. `/sys/fs/cgroup` is read-only there as well, which systemd could not live with.
- *A privileged one does.* `molecule test` for `monitoring` passed in the shared `ansible` image, started privileged by the rootless Podman of the `runner` account, idempotence and verify included. It took five minutes on the lab guest, much of it for pulling the test image. That was a container started by hand.
- *As a job of the molecule runner* it passes too, in four and a half minutes, with a memory peak of 3.1 GB, page cache included. The job runs as root in its container (`container.options: --user root`), because the image's own user cannot start containers there.
- The shared image needs Podman, `netavark`, `aardvark-dns`, `crun`, `nftables` (without `nft` no container gets a network) and `fuse-overlayfs`. The last one is for storage: the kernel's own overlay refuses to work on the job container's file system. Podman picks it by itself once it is installed (task 2.11).
- *What such a container reaches:* the host's disks, `/dev/kvm`, `/dev/mem` and the host's kernel settings are refused, and PostgreSQL, Redis, Prometheus, Forgejo and Artifact Keeper on loopback cannot be connected to. The device files are visible, but belong to an account that is not mapped.

**What the privilege costs.** A privileged container is a much weaker wall between the job and the account that runs it. Assume a hostile job gets out and becomes that account. It then has:

- *The runner's registration.* A runner tells Forgejo its labels itself, so whoever holds the registration can also claim `build` and `claude`. Measured: a registration made for `molecule` declared other labels and was given a job for one of them. Limited to one repository (`--scope <owner>/<repo>`), it got that repository's job, while the same job in another repository stayed queued. So the molecule runner is always registered for single repositories, never for the whole instance. Otherwise it could take ansible-forgejo's jobs, which hold the Claude token.
- *This repository's jobs,* even so: it could take the `sonar` job with `SONAR_TOKEN`, or report a check as passed that never ran. Nothing prevents that. It is accepted, because `main` is merged by the owner after reading the change, and the token can only upload an analysis.
- *The kernel's interface to root in a user namespace,* which is a larger target than an unprivileged container's. This is the reason for not giving the privilege to the first runner.

It does not have the first runner's account, its registration, its images or its cache.

**How it is built.** `roles/forgejo_runner` manages a list of runners instead of one. Each has its own account, subordinate ids, home, configuration, secret, labels, capacity and limits; the binary and the job image are shared. What belongs to a runner is named after its `service`, so the first one keeps its paths. Each is restarted only when its own files change, so a change to one does not interrupt the other's jobs.

Forgejo refuses a registration for a repository that does not exist, which is the state of a new server and of `carcosa` until this repository moves. The role then sets the runner up, leaves it stopped and says so, instead of failing the playbook. Any other error still fails it.

The molecule runner has no job cache: it would need two more ports that listen on every address, and a cache is a way from one job into the next.

On `carcosa` it gets 8 GB, two jobs at once and two threads. With the first runner's 32 GB that leaves 24 GB to the services. Together the runners may ask for nine of the eight threads; the services still get theirs, because systemd weighs `system.slice` the same as all users' slices together.

Any workflow can name `molecule`, including one on a branch nobody has read. The label therefore keeps nobody out. What limits the damage is the account, the repository scope and the slice's limits.

Alternatives considered:
- *Molecule outside CI,* before a merge by hand. No privilege anywhere, but nothing notices when it is forgotten.
- *Molecule on the GitHub mirror.* It would run after the merge, not before it, and keep a second CI system.
- *The host's Docker socket, or the first runner's Podman socket, in the job.* Either gives the job the runner's account, and Docker's gives it root on the host.
- *Molecule's Podman driver.* It needs a second driver configuration per scenario and still needs an engine.

### The Claude review

The port lives in ansible-forgejo and runs the Claude Code CLI headless:
- It checks out the pull request at its head without credentials and computes `git diff base...head`.
- It passes the earlier review bodies, read through Forgejo's API, as it does today.
- It runs `claude -p` with `--output-format json` and the same `--json-schema`, with `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB=1` and bubblewrap.
- A separate step posts one review through `POST /repos/{owner}/{repo}/pulls/{index}/reviews`, with inline comments and the same fallback to a body-only review that the current `post` job has.

**Trigger decision: a schedule in ansible-forgejo.** The review workflow runs every five minutes, lists this repository's open non-draft pull requests through Forgejo's API, and reviews each head commit it has not reviewed yet. It recognises those by its own earlier reviews, which name the commit they reviewed, as the current `post` job's reviews already do.

This repository then holds no token for the review at all, which keeps two requirements intact: "Valuable secrets stay out of this repository" and "Jobs holding a secret run only code from main".

*Alternative considered:* a step in this repository's pull request workflow that dispatches the review with a dispatch-only token. It reviews sooner, but it puts a second secret here and gives it to a job running on a pull request. Both specs would need an exception. Rejected for that. A delay of up to five minutes is acceptable for a review.

### Agent account and protected files

ansible-forgejo creates the bot account `agent` with write access to this repository and a branch protection rule on `agent/*`:
- pushes allowed for `agent`;
- protected file patterns `.forgejo/workflows/**;.github/**;.yamllint;.ansible-lint;ruff.toml;pyproject.toml;.gitleaks.toml;.pre-commit-config.yaml`.

A second rule on `main` allows no pushes except the owner's and requires the checks. Tags are protected so that only the owner creates them.

A protection rule only limits pushes to the branches it matches. Write access alone would let `agent` create `fix/x`, where no protected file pattern applies and the gate-integrity check passes, and a new workflow file there would run on push. So a **catch-all rule** (`*`, and `**` if Forgejo's globs need it for names with a slash) allows pushes by the owner only. The specific rules (`main`, `agent/*`, `gh-pages`) name who else may push to them; `renovate/*` has no rule and is left out of the catch-all (see below). Lab task 1.1 confirms which rule Forgejo applies when several match, and that `agent` pushing `x/y` is rejected. The same rule keeps the automatic job token, and `renovate`, from creating branches outside their own.

**Measured on the lab Forgejo (`add-forgejo` task 6.1, Forgejo 15.0.14 on `hastur`).** Rules `main` (owner only), `agent/*` (push whitelist `agent`, protected file patterns `.forgejo/workflows/**;.github/**;pyproject.toml`) and a catch-all, all pushes over HTTPS through the tunnel:

- On an *existing* `agent/*` branch, `agent`'s push is rejected for changing an existing workflow, adding a new one, adding a file under `.github/`, adding `pyproject.toml`, and deleting a workflow ("branch agent/x is protected from changing file …"). A README change is accepted. The contents API (web edit) refuses the same, with 403 "path is protected and can not be changed".
- **Nobody is exempt.** The repository owner, who is also a site administrator, is rejected the same way on an `agent/*` branch. Being on the push whitelist does not exempt from the file patterns either.
- **Creating an `agent/*` branch is rejected outright** whenever the base already contains a protected file, by push and by the branch API alike (`agent` and the owner): the new branch is compared against nothing, so every file in it counts as changed. With these patterns `agent` cannot open a branch at all. The design needs a way round this before `agent/*` works: for example, ansible-forgejo creating the agent's branch while the patterns are lifted (proven to work: create with the patterns empty, restore them, and pushes onto the branch are then checked commit by commit as above), or patterns that the base does not contain. To decide in this change.
- **Rule precedence.** A rule naming the branch exactly wins. Among glob rules the first in Forgejo's listing wins, and the listing is sorted by rule name, not by creation: with a `**` catch-all, `**` sorts before `agent/*` and took every `agent/*` push (the `agent/*` rule was never consulted, and the owner's push of a workflow change to `agent/x` was accepted under `**`). A `*` catch-all sorts after `agent/*` and does not cross a `/`: it rejected `agent` pushing `fix2`, but `agent` pushing `x/z` and `x/y` (with a new workflow file) was **accepted**. So neither spelling is the catch-all this section assumes. Options to decide here: name the catch-all so it sorts after `agent/*` and still crosses `/` (Forgejo's globs are gobwas globs with `/` as separator), or have ansible-forgejo restrict branch creation for `agent` another way.
  - **Solved (task 1.1, on the lab):** the catch-all is named `{zz,**}`. The listing is sorted by PostgreSQL's collation, which ignores punctuation, so `**` and `{**}` sort before `agent/*`, and an alternative that starts with letters sorts after it. The `zz` branch matches nothing of interest, and `**` crosses `/`. With `main`, `agent/*`, `renovate/*` and `{zz,**}` the listing is in that order. `agent` was rejected on `fix2`, `x/y`, `a/b/c`, `zz`, `agent/deep/er` and `main`, was accepted on `agent/x` for a README change, and was rejected there for `.forgejo/workflows/n.yml` and `pyproject.toml`. The owner could push `own/b2`.
  - A rule that sorts after it is never consulted, so no other glob rule may start with a letter sequence after `zz`. ansible-forgejo should check the order after writing the rules.
  - **A `renovate/*` rule does not work** (`self-host-renovate`, on the lab): Forgejo refuses force pushes and deletions on every branch a rule matches, and Renovate needs both. So `renovate/*` gets no rule and the catch-all leaves it out; the pattern is in that change's `design.md`. It follows that no account but the owner, `renovate` and `pages`, which has to push `gh-pages`, may have write access, so `agent` has to work from a fork as in `add-agent-worker`. It also leaves the automatic job token's access to `renovate/*` to be decided here.

`tasks.py`, `.githooks/**` and `tests/**` are left out of the push rule on purpose: agents legitimately change `tasks.py`. Those files are caught by the gate-integrity check, which only the owner can override.

### Gate-integrity check

A job compares the pull request's changed paths (`git diff --name-only base...head`) against both lists and fails if any path matches. It runs from the pull request's workflow file, but `.forgejo/workflows/` cannot change on an agent branch, so the job definition is the one from `main`.

**Scope: `agent/*` heads only.** The check exists because agents run unattended. The owner's own branches and Renovate's `renovate/*` branches pass it: the owner reads and merges both anyway, and Renovate changes gate files all the time (action pins in `.forgejo/workflows/`, tool versions in `pyproject.toml` and `.pre-commit-config.yaml`). Failing those would make the override routine, and a routine override stops meaning anything. Renovate's pull requests are not automerged (`self-host-renovate`), so a gate-file bump still waits for the owner.

**Override.** The owner overrides by merging with admin rights. That override is not per check: as far as Forgejo's branch protection goes, it waives every required check on that pull request, lint, test and security included. So the rule is that the owner overrides only when every other required check is green. Confirmed on the lab (task 1.5): with one of two required checks failing, a normal merge is refused for the admin too (405), and a forced one (`force_merge`) goes through. It waives all checks at once, and the pull request's timeline shows an ordinary merge by that user with no note that it was forced, so the override is not recorded as such. *Alternative:* required review approval by the owner. That would need a second account, since nobody can approve their own pull request.

### Secrets only on `main`

Every job is checked against the rule "a job that references `secrets.*` has only `push` (branches: `main`) or `schedule` triggers, and a `workflow_dispatch` trigger only together with a job condition `github.ref == 'refs/heads/main'`". A manual dispatch can name any branch, so without that condition it would run a branch's code with the secret. Tags are not on the list: nothing here holds a secret on a tag, and a release job belongs to ansible-forgejo. The rule is checked:
- by review now;
- by an Opengrep rule over `.forgejo/workflows/` (added to `tests/opengrep/local/`), so it is enforced rather than remembered.

**The automatic job token is not an Actions secret under this rule.** Forgejo hands every job a token whether the workflow names it or not, so naming it adds no exposure. The rule exempts it: the Opengrep rule ignores `secrets.GITHUB_TOKEN`, `secrets.FORGEJO_TOKEN`, `github.token` and `forgejo.token`, and the pull request security job passes it to reviewdog to post comments. What the token can do is handled instead by treating it as reachable from any branch's code: no protection rule trusts it, and the catch-all branch rule below keeps it from creating branches (see also the documentation site below).

**Measured on the lab (task 1.4), from a pull request job on a same-repository branch:**

- The token pushes to any branch no rule covers, comments on the pull request and opens pull requests. It is rejected on `main`.
- **`permissions:` in the workflow does not narrow it.** With `contents: read` it still pushed new branches. So it is no protection on Forgejo 15, whatever `Hardened workflows` asks for.
- With the catch-all rule in place, every push is rejected. The rule is what contains the token.
- What the token pushes or opens starts no workflow run.

**Fork pull requests, measured on the lab Forgejo (`add-forgejo` task 6.2).** A `pull_request` run from a fork by a user the repository does not trust is created blocked, `need_approval`, and runs only after someone with write access chooses "Approve once" or "Approve always" on the pull request. Once approved it runs *without* the repository's secrets: `${{ secrets.MYSECRET != '' }}` was `false` there and `true` for the same workflow on a same-repository pull request. Note the second half: a same-repository branch's pull request gets every secret, which is why the rule above, not Forgejo, is what keeps secrets on `main`.

### Documentation site

**Decision: publishing moves to ansible-forgejo.** A job in this repository would push with Forgejo's automatic token, and `gh-pages` would have to trust that token's identity. A pull request job from an `agent/*` branch gets the same identity and, for a branch of the same repository, possibly write access (lab task 1.4), while it runs the branch's `tasks.py`. Trusting the token would let agent code rewrite the site. So nothing in this repository publishes, and `docs.yml` is not ported.

The workflow in ansible-forgejo:
- runs every ten minutes and on manual dispatch, so the "on demand" publishing of today stays. A scheduled run does nothing unless `main`'s head differs from the commit named in the last `gh-pages` commit message; a manual dispatch skips that comparison and always republishes;
- checks out this repository's `main` as the `pages` account, which has read access to the repository (Forgejo requires signing in to view anything), and runs `invoke docs`, which is trusted code, since only the owner merges to `main`;
- checks out `gh-pages`, replaces its content with `public/` (`DOCS_OUT_DIR` in `tasks.py`) plus an empty `.nojekyll`, since GitHub Pages would otherwise run Jekyll over the branch and drop Antora's `_` directories, and commits with `main`'s commit id in the message;
- pushes as the `pages` bot account, whose token lives in ansible-forgejo. Branch protection on `gh-pages` allows that account only;
- runs in the shared `ansible` image. Its digest is pinned in ansible-forgejo and moved by the same self-hosted Renovate, and the job first compares it with the digest in this repository's `.devcontainer/Dockerfile` on `main` and fails on a mismatch, so the site is never built with a different toolchain than CI.

The push mirror carries `gh-pages` to GitHub; ansible-github sets Pages to "Deploy from a branch: gh-pages /". An optional second step copies the same files over SSH to a static nginx vhost on `carcosa`. That copy belongs to whichever change adds the vhost, not here.

*Alternative considered:* a `main`-only job here with a deploy key allowed on `gh-pages`. That puts a second secret in this repository, against "Valuable secrets stay out of this repository".

*Alternative, if the branch route fails:* keep `docs.yml` in `.github/workflows/`, allow Actions on the mirror for that one workflow, and rely on Forgejo ignoring `.github/workflows/` (verify first). This brings back GitHub Actions and is the second choice.

### GitHub side

ansible-github, on the mirror repository:
- Actions disabled;
- issues and pull requests disabled;
- Renovate app removed (`self-host-renovate`);
- branch protection on `main` removed, since the push mirror force-updates it;
- Pages from `gh-pages`.

The SonarQube Cloud project stays bound to the GitHub repository: the scanner uploads from Forgejo with `SONAR_TOKEN`, and the binding is only needed for the project's settings.

## Risks / Trade-offs

- [A job breaks out of the privileged molecule container] → It becomes an account that owns one runner registration for this repository and nothing else. See "What the privilege costs".
- [Molecule jobs take long: every job pulls the test image again, since nothing is kept between jobs] → `capacity` and the slice's limits of the molecule runner are set apart from the first one. Artifact Keeper can serve the image from its cache once it is live.
- [Protected file patterns do not catch added files, or do not apply per pattern as assumed] → `add-forgejo` confirms them on the lab before this change starts. The gate-integrity check is the second line either way.
- [A push-mirror failure leaves GitHub stale silently] → Forgejo shows the mirror's last-update time. A blackbox or API check on it belongs to `add-forgejo`'s monitoring.
- [Switching CI while pull requests are open] → Merge or close open pull requests first. Renovate is moved in its own change.
- [A pull request job's automatic token can write more than assumed] → No protection rule trusts it ("No protection rule trusts the job token"), so the worst it reaches is unprotected branches and comments. Lab task 1.4 recorded its scope: `permissions:` does not narrow it, and the catch-all rule is what keeps it off branches.
- [The SonarQube Cloud project's analysis dates] → Sonar rejects an analysis older than its last one. Keep `concurrency` with `cancel-in-progress: false` in the ported `sonar.yml`.

## Migration Plan

1. On the lab Forgejo: port `lint.yml` and `test.yml`, prove molecule on the second runner, and confirm the protected-file behaviour with an `agent` push.
2. On `carcosa`'s Forgejo: add `.forgejo/workflows/` next to `.github/workflows/`. Both CI systems run until the Forgejo checks are green on `main` and on a pull request.
3. ansible-forgejo: create `agent` and the branch protection, and schedule the review. ansible-github: switch off Actions, pull requests and issues on the mirror, and set Pages to the branch.
4. Remove `.github/workflows/` and the ansible-github-managed workflow files.

Rollback: re-enable Actions on the mirror and restore `.github/workflows/` from git. Nothing on GitHub is deleted before step 4.
