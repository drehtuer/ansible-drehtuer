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
- An agent cannot get a secret, weaken a gate unnoticed, or run code on a runner without the owner's approval.
- The GitHub mirror stays a passive copy, and the documentation site stays on GitHub Pages.

**Non-Goals:**
- Running Renovate (`self-host-renovate`).
- Changing what the checks check; they move unchanged.
- How agents are started and isolated. On `carcosa` that is `add-agent-worker`, which uses no workflow. This change only fixes what their account may do here.

## Decisions

### Workflow files: this repository's checks stay here, secret-holding workflows live in ansible-forgejo

`lint`, `test`, `security` and the pull request security job move to `.forgejo/workflows/` in this repository. The reason is the image-digest rule ("One container for development and CI"): Renovate has to move the digest in `.devcontainer/Dockerfile` and in every `container:` together, and a workflow written from another repository would split that pin across two repositories.

The workflows that need a secret live in ansible-forgejo: the Claude review, Sonar, release publishing to GitHub, and documentation publishing. ansible-forgejo writes no file into this repository.

*Alternative considered:* ansible-forgejo writes every workflow file, as ansible-github writes `claude-review.yml`. That would self-heal drift, but it breaks the digest rule. Changes to them reach `main` only through a pull request the owner merges.

### Forgejo specifics in the workflows

- `runs-on: build` instead of `ubuntu-26.04`. The molecule jobs use `runs-on: molecule`. `.github/actionlint.yaml` declares `build`, `claude`, `llm-local` and `molecule`.
- `uses: ./.github/actions/toolchain` keeps working: the path is relative to the checkout. The `# zizmor: ignore[self-repository]` comments stay, as long as actionlint still cannot parse the `$/` form.
- Forgejo reads `.forgejo/workflows/` and ignores `.github/workflows/` once the former exists. Confirmed on the lab (task 1.2): with a `push` workflow in each, only the one under `.forgejo/` ran.
- Forgejo-only keys (`enable-openid-connect`) are not needed by any workflow here. If one ever is, actionlint will reject the key and the workflow needs a scoped exception with its reason.
- `actionlint` gets `.forgejo/workflows/*.yml` as explicit arguments. `zizmor --offline` gets the same files, `.github/actions` and `.pre-commit-config.yaml`. Given the folder `.forgejo/workflows`, zizmor 1.33.1 skips it without a word. The hook's trigger list gains `.forgejo/workflows/*`.
- Forgejo shows the jobs of a matrix as "Molecule-1", "Molecule-2". The name is therefore spelled out as `Molecule (${{ matrix.role }})`. A required check is named after workflow, job and event: `Test / Molecule (apt) (pull_request)`.
- Until task 5.2 the jobs exist twice, in `.github/workflows/` for GitHub and in `.forgejo/workflows/` for Forgejo. Renovate's `github-actions` manager reads both folders, so the image digest moves in both.

### Molecule in CI: a second runner, only for molecule

The molecule scenarios use the Docker driver with systemd-enabled, privileged containers. The `build` runner has no Docker socket and runs its jobs unprivileged (`add-forgejo-runners`).

**Decision (the owner's, 2026-12-25): a second runner on `carcosa`, under an account of its own, whose job containers are privileged and which serves only the label `molecule`.** The job starts its own Podman service inside the job container and points the Docker driver at it with `DOCKER_HOST`, so `molecule.yml` and the Dev Container stay unchanged. The first runner stays as it is: unprivileged, with no engine socket in any job.

"Privileged" means root inside that account's user namespace, not on the host.

**Measured on the lab (`hastur`, Podman 5.7):**

- *An unprivileged job container does not work.* Starting any container inside it fails with "crun: mount `proc` to `proc`: Operation not permitted": the kernel refuses a new `/proc` in a user namespace whose own `/proc` is partly masked, which is what makes a job container unprivileged. `/sys/fs/cgroup` is read-only there as well, which systemd could not live with.
- *A privileged one does.* `molecule test` for `monitoring` passed in the shared `ansible` image, started privileged by the rootless Podman of the `runner` account, idempotence and verify included. It took five minutes on the lab guest, much of it for pulling the test image. That was a container started by hand.
- *As a job of the molecule runner* it passes too, in four and a half minutes, with a memory peak of 3.1 GB, page cache included. The job runs as root in its container (`container.options: --user root`), because the image's own user cannot start containers there.
- *All seven scenarios as jobs of `test.yml`* (Forgejo 15.0.15, two at a time as on `carcosa`): four to eight minutes each, with a peak of 7.5 GB for the whole slice, page cache included, and nothing killed. `time` failed at first: the role's `hwclock --systohc` may not set the host's clock from there, which is as it should be. Its `prepare.yml` now puts a stand-in in front of that command.
- The shared image needs Podman, `netavark`, `aardvark-dns`, `crun`, `nftables` (without `nft` no container gets a network) and `fuse-overlayfs`. The last one is for storage: the kernel's own overlay refuses to work on the job container's file system. Podman picks it by itself once it is installed (task 2.11).
- *Where the storage is* decides how long a scenario takes on `carcosa`, whose hard disks were up to 98 % busy during the first run there: 5 to 20 minutes per job. On the lab guest, with its disk held to 200 operations and 150 MB a second and `carcosa`'s limits, `molecule test` took 278 s for `cron` and 546 s for `monitoring`, running at once. With the storage in memory it took 131 s and 238 s, and the kernel's own overlay works there, so `fuse-overlayfs` is not used. The storage held at most 1.7 GB per job. All seven scenarios pass with a cap of 3 GB each, and nothing was killed at the runner's 8 GB (task 2.16). On `carcosa` the seven jobs then took 14 minutes together instead of 33, 3 to 6.5 minutes each, and the disk was busy 40 % of the time on average instead of 81 %.
- *What such a container reaches:* the host's disks, `/dev/kvm`, `/dev/mem` and the host's kernel settings are refused, and PostgreSQL, Redis, Prometheus, Forgejo and Artifact Keeper on loopback cannot be connected to. The device files are visible, but belong to an account that is not mapped.

**What the privilege costs.** A privileged container is a much weaker wall between the job and the account that runs it. Assume a hostile job gets out and becomes that account. It then has:

- *The runner's registration.* A runner tells Forgejo its labels itself, so whoever holds the registration can also claim `build` and `claude`. Measured: a registration made for `molecule` declared other labels and was given a job for one of them. Limited to one repository (`--scope <owner>/<repo>`), it got that repository's job, while the same job in another repository stayed queued. So the molecule runner is always registered for single repositories, never for the whole instance. Otherwise it could take ansible-forgejo's jobs, which hold the Claude token.
- *This repository's jobs,* even so: it could report a check as passed that never ran. Nothing prevents that. It is accepted, because `main` is merged by the owner after reading the change, and this repository holds no secret to take.
- *The kernel's interface to root in a user namespace,* which is a larger target than an unprivileged container's. This is the reason for not giving the privilege to the first runner.

It does not have the first runner's account, its registration, its images or its cache.

**How it is built.** `roles/forgejo_runner` manages a list of runners instead of one. Each has its own account, subordinate ids, home, configuration, secret, labels, capacity and limits; the binary and the job image are shared. What belongs to a runner is named after its `service`, so the first one keeps its paths. Each is restarted only when its own files change, so a change to one does not interrupt the other's jobs.

Forgejo refuses a registration for a repository that does not exist, which is the state of a new server and of `carcosa` until this repository moves. The role then sets the runner up, leaves it stopped and says so, instead of failing the playbook. Any other error still fails it.

The molecule runner has no job cache: it would need two more ports that listen on every address, and a cache is a way from one job into the next.

On `carcosa` it gets 16 GB, four jobs at once and four threads. With the first runner's 24 GB that leaves 24 GB to the services, and 20 GB since the review has a runner of its own (see "The Claude review"). It began with half of that, and the first runner with 32 GB and two jobs. Three runs at once then kept jobs waiting for up to 20 minutes, while the CPU was at most 61 % busy, 48 GB of memory stayed available and the molecule runner was throttled in two of three periods. The disks were up to 71 % busy, mostly from the first runner's jobs, so that one got only one job more. Together the runners may ask for 11 of the eight threads; the services still get theirs, because systemd weighs `system.slice` the same as all users' slices together.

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

This repository then holds no token for the review at all, which keeps "This repository holds no secret" intact.

*Alternative considered:* a step in this repository's pull request workflow that dispatches the review with a dispatch-only token. It reviews sooner, but it puts a secret here and gives it to a job running on a pull request. Rejected for that. A delay of up to five minutes is acceptable for a review.

**A runner of its own for the review.** On `carcosa` the first review came about 17 minutes after the push and the second about 8, because the review shared the first runner and queued behind the `build` jobs of the same pull request. So `claude` moves to a third runner, built like the first:

- It is registered for ansible-forgejo only, where the review and its token are. A workflow in another repository that names `claude` gets no runner, so nothing but a review can take the place.
- It runs one job at a time. The review's workflow allows one run at a time anyway, and its two jobs follow each other.
- It has no job cache, since the review uses none and a cache takes two more ports that listen on every address.
- On `carcosa` it gets 4 GB and two threads, which leaves 20 of the 64 GB to the services.

*Alternative considered:* a higher capacity for the first runner. More `build` jobs would fill it as before, and they are held back by the disks.

### What each account may do

**Decided (task 3.0): only the owner, `renovate` and `pages` have write access.** `agent` has read access and works from a fork, as in `add-agent-worker`. The same goes for any other agent, the one on `Cthugha` included.

| Account | Access | May write |
| --- | --- | --- |
| owner | administrator | `main` (push and merge), tags, every branch |
| `renovate` | write | `renovate/*` |
| `pages` | write | `gh-pages`, and `renovate/*` because that is open |
| `agent` | read | its own fork |
| automatic token, job on a branch of this repository | write | `renovate/*`, see below |
| automatic token, job of a pull request from a fork | read | comments |

`pages` is trusted with that: its token is used only in ansible-forgejo, by code from `main`.

**Why a fork.** This change planned write access for `agent`, a rule on `agent/*` with protected file patterns, and a gate-integrity check. The lab showed that this does not hold together:
- Under those patterns `agent` could not create a branch at all: a new branch is compared against nothing, so every protected file in it counts as changed.
- `renovate/*` can have no rule (below), so an account with write access could push a workflow there.
- A branch in this repository gives its jobs a token with write access.

**Measured for a pull request from the fork (Forgejo 15.0.15, on `hastur`):**
- The run is created blocked and starts only when someone with write access approves it on the pull request. `agent` cannot approve its own (404).
- "Approve once" covers the runs waiting at that moment. The next push is blocked again.
- An approved job saw no secret, and its token could neither push to any branch or tag, write a file, start a workflow, nor merge. It could comment and post a review, an approving one included, so an approval by `forgejo-actions` means nothing.
- **The fork itself is a way round the approval.** Actions are off in a new fork, but `agent` owns it and can switch them on. A workflow with `on: push` then ran on the `build` runner at once. The runner is registered for the whole instance, so it serves that repository too.
- With the runner registered for the owner instead (`scope: "{{ forgejo.admin.name }}"`), the same workflow stayed queued, and jobs in the owner's repositories ran. The runner kept its UUID, and a second run of the role changed nothing. This has to be in place before the account exists (task 3.1).

**What the approval does not replace.** A changed workflow, `tasks.py` or test runs as changed once it is approved, and the pull request can change any check that would complain. So the owner looks at the diff before approving. The Claude review helps: it runs from ansible-forgejo, where the pull request cannot change it, and names the changed gate files first (`.forgejo/`, `.github/`, `tasks.py`, `.githooks/`, `tests/`, `pyproject.toml` and the linters' configuration).

### Branch rules

`main` allows pushes and merges by the owner only and requires the checks. `gh-pages` allows pushes by `pages` only. Tags are protected so that only the owner creates them. The merge whitelist is a setting of its own: without it, an account with write access can merge its own pull request (`self-host-renovate`).

A rule only limits pushes to the branches it matches, so a **catch-all rule** keeps every other branch to the owner. Measured on the lab:

- **Precedence.** A rule naming the branch exactly wins. Among glob rules the first in Forgejo's listing wins, and the listing is sorted by rule name, by PostgreSQL's collation, which ignores punctuation. So the catch-all starts with `zz` to come last. A rule sorted after it is never consulted.
- `**` crosses a `/`, `*` does not.
- **`renovate/*` gets no rule.** Forgejo refuses force pushes and deletions on every branch a rule matches, whoever pushes, and Renovate needs both. The catch-all leaves these branches out; the pattern is in the `design.md` of `self-host-renovate`.
- The owner overrides a failing required check by merging with admin rights (task 1.5). That waives every required check on that pull request, and the timeline does not record it. So the owner does it only when every other check is green.

### No secret in this repository, and what the job token may do

**Decided (task 3.0): the automatic token may write to `renovate/*`, and this repository therefore holds no Actions secret.**

Forgejo gives every job a token, whether the workflow names it or not. For a job on a branch of this repository it has write access, fixed in Forgejo's code (`GetActionRepoPermission`): there is no setting for it, and `permissions:` does not narrow it.

**Measured, from a pull request job on a branch of this repository:**

- With the rules above it is rejected on `main`, `gh-pages`, tags and every other branch, but it can push, force-push and delete `renovate/*`.
- **It can start a workflow of its own.** A push made with the token starts nothing. But the token may dispatch a workflow by hand, on any branch, and the file is taken from that branch. The job pushed `renovate/e2` with a new workflow, dispatched it, and that run printed the length of `SONAR_TOKEN`. A guard such as `if: github.ref == 'refs/heads/main'` does not help, since the pushed file does not have it.
- It can set a commit status, so it can make a check look green, and it can post an approving review.
- It cannot read or set secrets, read or change rules, add keys, webhooks or collaborators, change or see another repository, or merge.

So a secret stored here is within reach of any code that runs in a pull request job. After the change to forks, that is code from the owner's branches and from Renovate's, and Renovate's pull requests run newly released versions of the tools. The options:

- *No secret here.* **Chosen.** `SONAR_TOKEN` was the only one, and Sonar only needs a checkout of `main`. The workflow moves to ansible-forgejo next to the publishing one, and a dispatched run finds nothing to take.
- *Keep `SONAR_TOKEN`,* since it can only upload an analysis. Rejected: the rule "jobs with a secret run only code from `main`" would be written down and not true.
- *A rule on `renovate/*`.* Not possible, see above.

What remains, and is accepted:
- Code in a pull request job can change another open Renovate branch. The owner sees the change in the diff before merging.
- It can start jobs on the `build` and `molecule` runners. It already runs there.
- **A green check is no proof against hostile code,** only against mistakes. For an update of a tool the checks themselves run, the owner reads the diff and the job's log, not just the check mark.

An Opengrep rule over `.forgejo/workflows/` (in `tests/opengrep/local/`) reports any use of `secrets.*` except the automatic token, so a secret does not come back unnoticed.

**Fork pull requests, measured on the lab Forgejo (`add-forgejo` task 6.2).** A `pull_request` run from a fork by a user the repository does not trust is created blocked, `need_approval`, and runs only after someone with write access chooses "Approve once" or "Approve always" on the pull request. Once approved it runs *without* the repository's secrets: `${{ secrets.MYSECRET != '' }}` was `false` there and `true` for the same workflow on a same-repository pull request. Note the second half: a same-repository branch's pull request gets every secret, which is why none is stored here.

### Ansible collections: from the cache, by the tags in requirements.yml

`requirements.yml` names the collections by GitHub repository and release tag since Galaxy went down on 2026-12-26. The runners should not depend on GitHub either. git cannot go through Artifact Keeper, and `ANSIBLE_GALAXY_SERVER` has no say over an entry with a git address.

GitHub offers every tag as an archive, and Artifact Keeper can cache those as plain files. So on a runner, `install_collections.py` in the toolchain action turns each entry into the address of its archive in the cache, unpacks it and installs from the folder. The result is the same as from the clone.

- One list of versions: `requirements.yml`, which Renovate updates as before.
- GitHub's CI, the Dev Container and a rebuild of `carcosa` have no `ARTIFACT_KEEPER_URL` and clone from GitHub as before. The host that runs the cache can be rebuilt without it.
- A new version is fetched by the first job that asks for it. If that fails, the job fails: like npm and pip, it does not go around the cache, or a broken cache would go unnoticed.
- Artifact Keeper does not know that a tag is fixed. Left alone, it asks GitHub again after five minutes and stops serving its copy after an hour's outage. The remote therefore keeps what it has for ten years, the longest it accepts. The eviction after 180 days without a download still applies.

On the lab, with GitHub and Galaxy blocked for the job and for Artifact Keeper, all five collections were installed from the cache, and a version it did not have failed with its address. With GitHub reachable, the same script without `ARTIFACT_KEEPER_URL` installed exactly the same files. With the upstream blocked, a copy past its lifetime was refused, and served again once the lifetime was ten years.

Not chosen: publishing the collections into `ansible-internal`. It needs a job with write access, a list of which repository holds which collection (`community.library_inventory_filtering` holds `community.library_inventory_filtering_v1`), and a second source for a new version until that job has run.

Galaxy is cached as well, for collections named without a source: `ansible/ansible`, which `ANSIBLE_GALAXY_SERVER` points at. Nothing here uses it today.

### Documentation site

**Decision: publishing moves to ansible-forgejo.** A job in this repository would push with Forgejo's automatic token, and `gh-pages` would have to trust that token's identity. A pull request job from any branch of this repository gets the same identity and write access, while it runs the branch's `tasks.py`. Trusting the token would let that code rewrite the site. So nothing in this repository publishes, and `docs.yml` is not ported.

The workflow in ansible-forgejo:
- runs every ten minutes and on manual dispatch, so the "on demand" publishing of today stays. A scheduled run does nothing unless `main`'s head differs from the commit named in the last `gh-pages` commit message; a manual dispatch skips that comparison and always republishes;
- checks out this repository's `main` as the `pages` account, which has read access to the repository (Forgejo requires signing in to view anything), and runs `invoke docs`, which is trusted code, since only the owner merges to `main`;
- checks out `gh-pages`, replaces its content with `public/` (`DOCS_OUT_DIR` in `tasks.py`) plus an empty `.nojekyll`, since GitHub Pages would otherwise run Jekyll over the branch and drop Antora's `_` directories, and commits with `main`'s commit id in the message;
- pushes as the `pages` bot account, whose token lives in ansible-forgejo. Branch protection on `gh-pages` allows that account only;
- runs in the shared `ansible` image. Its digest is pinned in ansible-forgejo and moved by the same self-hosted Renovate, and the job first compares it with the digest in this repository's `.devcontainer/Dockerfile` on `main` and fails on a mismatch, so the site is never built with a different toolchain than CI.

**Sonar runs next to it, in a workflow of its own.** Every ten minutes and on manual dispatch it checks out `main` with its full history as `pages`, and scans it unless SonarQube Cloud's last analysis already names `main`'s head. It runs the scanner only, no code of this repository.

The push mirror carries `gh-pages` to GitHub; ansible-github sets Pages to "Deploy from a branch: gh-pages /". An optional second step copies the same files over SSH to a static nginx vhost on `carcosa`. That copy belongs to whichever change adds the vhost, not here.

*Alternative considered:* a `main`-only job here with a deploy key allowed on `gh-pages`. That puts a secret in this repository, against "This repository holds no secret".

*Alternative, if the branch route fails:* keep `docs.yml` in `.github/workflows/`, allow Actions on the mirror for that one workflow, and rely on Forgejo ignoring `.github/workflows/` (verify first). This brings back GitHub Actions and is the second choice.

### GitHub side

ansible-github, on the mirror repository:
- Actions disabled, unless Pages needs them. That is open: see "Pages and Actions" in the `design.md` of `mirror-repositories-to-github`;
- issues, pull requests and Dependabot's security updates disabled;
- no managed files any more, since the next mirror push would remove them;
- Renovate app removed (`self-host-renovate`);
- the rulesets removed, since the push mirror force-updates `main`;
- Pages from `gh-pages`, once the first mirror push has brought that branch.

The SonarQube Cloud project stays bound to the GitHub repository: the scanner uploads from ansible-forgejo with `SONAR_TOKEN`, and the binding is only needed for the project's settings.

## Risks / Trade-offs

- [A job breaks out of the privileged molecule container] → It becomes an account that owns one runner registration for this repository and nothing else. See "What the privilege costs".
- [Molecule jobs take long: every job pulls the test image again, since nothing is kept between jobs] → `capacity` and the slice's limits of the molecule runner are set apart from the first one. Artifact Keeper can serve the image from its cache once it is live.
- [The owner approves a fork's run without a look at the workflow it changes] → The Claude review names changed gate files first. An approved job still gets no secret and a token that can only comment.
- [A push-mirror failure leaves GitHub stale silently] → Forgejo shows the mirror's last-update time. A blackbox or API check on it belongs to `add-forgejo`'s monitoring.
- [Switching CI while pull requests are open] → Merge or close open pull requests first. Renovate is moved in its own change.
- [A pull request job's automatic token writes to `renovate/*` and starts workflows] → No secret is stored here, and the owner reads a Renovate diff before merging. See "No secret in this repository".
- [The SonarQube Cloud project's analysis dates] → Sonar rejects an analysis older than its last one. Keep `concurrency` with `cancel-in-progress: false` in the ported Sonar workflow.

## Migration Plan

1. On the lab Forgejo: port `lint.yml` and `test.yml`, and prove molecule on the second runner.
2. On `carcosa`'s Forgejo: add `.forgejo/workflows/` next to `.github/workflows/`. Both CI systems run until the Forgejo checks are green on `main` and on a pull request.
3. ansible-forgejo: create the accounts and the branch protection, and schedule the review, Sonar and publishing. `agent` only once the runner is limited to the owner (task 3.1).
4. Switch over in one session, in the order of `mirror-repositories-to-github` (`tasks.md`, section 4): ansible-github stops writing files and changes the settings on GitHub, `.github/workflows/` is removed in Forgejo, the mirror starts, and Pages moves to the branch.

Rollback: re-enable Actions on the mirror and restore `.github/workflows/` from git. Nothing on GitHub is deleted before step 4. Remove the deploy key first, or the mirror overwrites what is restored there.
