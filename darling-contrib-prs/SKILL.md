---
name: darling-contrib-prs
description: Integrate pull requests from outside contributors into the darlinghq repositories. Covers reading every comment first; reviewing against AGENTS.md and the maintainer's standing policies; building and testing before and after in a real Darling; gathering macOS evidence; a verdict per PR (merge as is, merge with fixes through a carry branch, hold, do not merge, ask the maintainer); merging in the right order; and reporting. Use when asked to review, validate, merge or triage contributor PRs, or to process a batch or round of them.
---

# Integrating contributor pull requests

This skill is the workflow for taking pull requests from outside contributors into the darlinghq repositories.
- **What is allowed:** `AGENTS.md` in the Darling repository. It wins over this file.
- **Where things live on your machines:** your team's local setup notes, such as a slot or claim system for shared build hosts, Mac addresses, and the files where queues and verdicts are kept. Read them alongside this skill.

The work builds on **darling-guest-testing** (building only what changed, guest test programs, X11 and Wayland runs, ground rules) and **darling-debugging**. Read their ground rules first.

## Roles

A batch of PRs usually involves two kinds of agent:
- **Coordinator:** the session the maintainer talks to. It picks PRs, starts reviewers, reads verdicts, merges, and reports to the maintainer.
- **Reviewer:** reviews, builds, tests and gathers Mac evidence, may push a *carry branch* (section 4), and writes a verdict.

  A reviewer never:
  - opens, merges, approves, comments on or closes a PR;
  - pushes to a contributor's branch or to a default branch.

If you work alone, you do both, but keep the steps separate: verdict first, merge after.

The **maintainer** has the final say on everything marked MAINTAINER below.

## 1. Intake

1. **List** the open PRs across the organisation, newest first: `gh search prs --owner darlinghq --state open --sort created`, or per repository with `gh pr list -R darlinghq/<repo>`.
2. **Skip** PRs that:
   - the maintainer authored, unless you opened them yourself;
   - already have a verdict and have had no new commits since.
3. **Batch** related PRs together, at most about ten per reviewer. Keep stacked PRs, and PRs that touch the same files, in one batch.
4. **Read every comment and review before anything else:**
   - `gh pr view N -R darlinghq/<repo> --comments`;
   - `gh api repos/darlinghq/<repo>/pulls/N/comments`.

   If a maintainer or reviewer has questioned the PR's purpose or approach, or asked the author something still unanswered, the verdict is **MAINTAINER**. Never merge it.

## 2. Review: read the change

Check each item. A failure decides the verdict, or becomes a fix you add (section 4).

- **Contract, not app.** The change must implement documented behaviour, or a quirk backed by evidence (AGENTS.md sections 1 and 3).
  - No bundle-ID, app-name or version checks.
  - No special cases "to make app X work".
  - No heuristics standing in for semantics, e.g. window behaviour chosen by window size.
- **Closer to macOS.** Only merge changes that bring Darling closer to macOS. A change that deviates from observed macOS behaviour is dropped, or corrected to match. Where macOS versions differ, follow the widest behaviour, usually the oldest version with the API (e.g. Mojave), so that old applications keep working.
- **Layering** (AGENTS.md section 2).
  - The fix must be in the layer where the bug originates.
  - It must not re-implement a lower layer privately.
  - It must not add an upward dependency or a cycle.
- **Quirks.** Every undocumented behaviour needs:
  - a self-contained `QUIRK:` comment giving the behaviour, the evidence and its tier, the OS versions, and the test;
  - a test that fails without it.
- **Provenance and licences** (AGENTS.md sections 4, 5 and 7).
  - No verbatim third-party code without a compatible declared licence and attribution.
  - Nothing from Apple's corecrypto, or from any source-available-but-not-free Apple release.
  - No disassembly of Apple binaries.
  - A PR that imports a library must name its licence. Check the licence yourself.
- **Copyright lines.** Contributors keep their own copyright lines on files they wrote. Never rewrite them.
- **Private symbols.** These are acceptable when real applications import them; a contributor's statement that apps import them is enough. Each one still needs a test, and its behaviour must come from black-box observation, never from Apple binaries.
- **No leftovers** (AGENTS.md section 6). No debug printing, probes, env-var-gated diagnostics, commented-out code or `TODO remove`.
- **Tests** (AGENTS.md section 8).
  - Expect tests derived from the contract or from observation, including negative and edge cases.
  - A check that only lists names or confirms a symbol exists is weak for a behaviour change. Ask for a behavioural test, or add one.
- **Never merged by an agent:**
  - **Submodule-bump-only PRs** in the superproject. The maintainer bumps submodules with an action. Verdict: DO NOT MERGE.
  - **Changes under `.github/workflows`.** The base-branch policy blocks them. If correct, the verdict is MAINTAINER, because they need the maintainer's bypass.
  - **Crypto, Security, authentication, sandboxing and code-signing changes.** AGENTS.md section 5 requires a separate human check, and security-sensitive quirks need maintainer approval. Review them technically, then give the verdict MAINTAINER. **darling-corecrypto** PRs are always reviewed and merged by the maintainer only.
- **Security posture.** In Darling, security features exist for compatibility. Nothing is enforced by default, and Darling may be more permissive than macOS. A PR that adds enforcement needs MAINTAINER.
- **Build and toolchain.**
  - No linker tricks that hide library bugs.
  - CMake never downloads sources or toolchains.
  - Don't wrap a host Linux library where an Apple open-source library should be imported instead. Genuine host integration, such as codecs, is fine.

## 3. Validate: build and test

1. **Use a machine of your own.** On a shared build host, claim it the way your local setup notes say, and confirm the claim succeeded before touching its checkout.
2. **Integration branch.** For each repository, start from a fresh default branch, with submodules on their current heads. Merge each contributor head unchanged:

   ```
   git merge --no-ff -m "Merge darlinghq/<repo>#N (<title>)" <contributor head>
   ```

   Resolve conflicts between PRs of the batch here, and record how.
3. **Before.** Build and install the default branch. Run the PR's own tests, and any you add, on x86_64 and i386 in the guest.
4. **After.** Build and install the integration branch, then run the same tests.
   - A good test **fails, or does not build, before** the change and **passes after** it. A test that already passes before proves nothing, so say so.
   - **Window-system changes** must be tested on both X11 and Wayland. A fix that works on one backend only is incomplete.
   - **A GUI hang or timeout** is a bug to explain, never a flake to retry.
5. **Regression set.** Run your regression set, plus any suite the change touches.
6. **macOS evidence.** Every behaviour the code or tests rely on that isn't documented needs evidence from a real Mac, through black-box calls to public API.
   - **How:** probe programs, or, on a Mac without a compiler, a scripting language with a foreign-function interface. For example, a 32-bit Python 2.7 with `ctypes` can call Carbon on Mojave.
   - **Mac hygiene:**
     - run `sw_vers` first;
     - use one temporary directory per probe, removed afterwards;
     - record no machine identifiers;
     - play no sound;
     - run nothing that looks like malware probing.
   - **Where versions differ,** follow the widest behaviour.
7. **Restore.** Rebuild and reinstall the default branch, check that `darling shell /bin/echo up` works, remove your scratch files, and release any claim.

## 4. Verdicts

Give one verdict per PR:

| Verdict | Meaning | What happens |
|---|---|---|
| **MERGE AS IS** | Correct, tested (fails before, passes after), no rule problems | Merged as it is |
| **MERGE WITH FIXES** | Right in substance, but needs changes you can make yourself: a missing test, a quirk to match macOS, a build fix, a leftover to remove, a layer to move to, a conflict to resolve | Merged through a carry PR |
| **HOLD** | Can't merge yet: missing evidence, an unresolved behavioural difference, too large to verify, waiting on another PR | Stays open; the verdict says exactly what is needed |
| **DO NOT MERGE** | Moves away from macOS, app-specific hack, licence or provenance problem, bump-only, duplicate of merged work | Left for the maintainer to close; the verdict gives the reason |
| **MAINTAINER** | Disputed in comments, a workflow change, crypto, a security-sensitive quirk, or a design or policy question | Listed under questions for the maintainer |

**Carry branches** are how MERGE WITH FIXES lands.
- **What it is:** a new branch in the darlinghq repository, named `carry-<repo>-<N>`. It holds the contributor's head with your commits on top.
- **Their commits** stay unchanged, with their authorship.
- **Your commits:**
  - use the identity your project setup prescribes, with no AI attribution lines;
  - have messages that describe the change;
  - name no applications, hosts or local paths.
- **Keep it minimal:** only what the verdict lists. Each fix states why: macOS evidence, a rule, or a test.
- **Never** force-push, and never push to the contributor's branch.

## 5. The verdict file

Write one file per batch. It contains:
- **A header:**
  - the base SHAs;
  - which PRs were integrated together, and how conflicts were resolved;
  - the Macs and OS versions used;
  - which PRs had maintainer comments.
- **A summary table:** `| PR | Verdict | One line |`.
- **For each PR:**
  - what it does;
  - the review findings, against section 2;
  - the tests before and after, per architecture, and per backend where relevant;
  - the Mac evidence;
  - the carry branch and its commits;
  - for HOLD, DO NOT MERGE and MAINTAINER, exactly what is needed.
- **The regression result** and the restore state.
- **Questions for the maintainer,** each with a recommendation.

The PR bodies you write mention no applications, hosts or local paths. Each has a **Testing** section and a **Provenance** note (AGENTS.md section 7).

## 6. Merging (coordinator)

Before each merge:
- **Re-read the comments.** If anything new questions the PR, stop.
- **Check the head SHA** still matches what was tested. If the contributor pushed since, review the new commits.
- **Trust your own results.** Your own build and guest tests decide; don't wait for GitHub CI.

How to merge:
- **MERGE AS IS:** `scripts/contrib-merge.sh <repo> <N>`. It marks the PR ready and merges it with a merge commit.
- **MERGE WITH FIXES:** `scripts/contrib-merge.sh <repo> <N> carry-<repo>-<N>`. It opens a carry PR with the original title and body (AI attribution lines stripped), merges it, then thanks the contributor on the original PR and closes it.

**Order:**
1. Submodule repository PRs first.
2. The maintainer then updates the superproject's gitlinks. Never open a bump-only PR yourself.
3. Then the superproject PRs that need them.
4. For stacked PRs, the base first. Before deleting a merged base branch, retarget the PRs stacked on it to the default branch, because deleting the base closes them.

**Never merge:**
- HOLD, DO NOT MERGE or MAINTAINER items;
- anything untested;
- darling-corecrypto PRs.

**Rejecting.** Don't close or comment on rejected PRs yourself. The maintainer closes them, or asks you to comment. If asked, draft the text first and post it only once approved. Be factual: say what macOS does, with the evidence, and what would make the PR mergeable.

## 7. Afterwards

- **Tell the maintainer,** briefly:
  - what was merged, and what fixes were added;
  - what is held, and why;
  - the open questions.
- **Update** whatever review lists or progress logs your setup keeps.
- **Clean up:**
  - delete carry and integration branches once their PRs are merged, retargeting stacked PRs first;
  - remove scratch;
  - check that every machine you used is restored and released.
