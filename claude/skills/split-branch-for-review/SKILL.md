---
name: split-branch-for-review
description: Rebuild the changes of a branch as a new linear series of small, semantically connected commits, so that a reviewer can read the change commit by commit. The commits go onto a new review head branch on top of a review base branch, both named after the source branch, in a separate worktree. The source branch stays untouched. Use it in two situations. First, the user wants to review someone else's branch or merge request in small steps. Second, the user wants to prepare their own branch, merge request or pull request so that colleagues can review it commit by commit. Trigger on requests such as split the changes into commits, make this branch reviewable, review commit by commit, clean up the history for review, or prepare my MR for review. Not for squashing or rebasing a branch before merge, and not for rewriting the source branch itself.
---

# Split a branch for review

A branch usually has a long, noisy history: fixups, reverts, merges from the main branch and from
dependency branches. A reviewer wants the net change, cut into steps that each make one point. This
skill builds that series from the net diff. It ignores the source history.

Invoking this skill is the request to create commits on the two new branches. It is not a request to
commit anywhere else or to push. The skill ends with the review branches; the user decides what to do
with them.

## Two modes

Decide the mode first. It changes the plan step, the verification and the report.

- **Review mode.** The user reviews a branch that someone else wrote. The user does not know the
  change yet, so they cannot judge a commit plan. The commits exist only for this review.
- **Author mode.** The user prepares their own branch for the review of colleagues. The user knows the
  intent and can judge the plan. The commits may become the history of the merge request.

Take the mode from the request. If the request does not say, compare `git config user.email` with the
authors of `git log <base>..<source>`. Ask the user when the authors are mixed.

## Invariants

- **The review head has the same tree as the source tip, except for the report file.** In review
  mode, the last review commit adds the report file `REVIEW.md` (step 5). In author mode, there is
  no report file. Check it with `git diff --name-status <source> <review head>`. In review mode, it
  must list `REVIEW.md` with status `A` and nothing else. In author mode, it must print nothing.
  Without this check, a change can silently drop out of the series, and the reviewer approves
  something other than the branch.
- **The source branch and its worktree stay unchanged.** Do all work in the new worktree. Do not use
  `git stash`, because all worktrees share the stash stack.
- **No push.**
- **Reformat nothing.** The trees must match the source apart from the report file, and the source
  is already formatted.

## Procedure

### 1. Resolve the source and the base

The source is the current branch, unless the user names another one. Split only committed changes.
If the source worktree has uncommitted changes, say so and leave them out.

The base decides what the reviewer sees:

1. Find the target branch. Use the target of the merge request or pull request of the source if one
   exists and a GitLab or GitHub tool is available. Otherwise use the default branch of the remote,
   `git symbolic-ref refs/remotes/origin/HEAD`. If neither works, ask.
2. Start from `git merge-base <target> <source>`.
3. List the merges on the source: `git log --merges --first-parent --format='%h %p %s' <base>..<source>`.
   For each second parent, check `git merge-base --is-ancestor <parent> <target>`. A merged branch
   that is not in the target would show up in the review although it is not the source's own work.
4. If exactly one such dependency branch exists, use the commit the source merged last from it as the
   base. Check that the merge base from step 2 is an ancestor of it.
5. If several dependency branches exist, or the source merged the target after the dependency branch,
   no single existing commit is a clean base. Ask the user.

Tell the user which base you use and why. This is the one decision a reviewer can judge without
knowing the change: which work belongs to the review.

### 2. Plan the commits

The diff can have hundreds of files, so plan from the summary first and read file contents group by
group:

```bash
git diff --stat -M <base> <source>
git diff --dirstat=files <base> <source>
git log --first-parent --format=%s <base>..<source>   # subjects hint at the themes
```

Cut the diff into commits along these rules:

- **One point per commit.** The subject states that point in one sentence. If the subject needs an
  "and", the commit is probably two.
- **Mechanical changes stand alone.** Renames, moves, replacements of deprecated APIs and signature
  changes with their caller updates go into their own commits, so the reviewer can skim them. A commit
  that moves or renames a file contains only the edits the move forces, such as the type name and its
  references. Git then shows it as a rename at high similarity.
- **Each commit compiles where the split allows it.** A change that breaks callers goes into the same
  commit as the caller updates. A new type or API comes before its first caller. The removal of old
  code comes after the migration of its last caller.
- **The core change comes early.** Order the commits so that the reviewer reaches the commits with
  the core logic as early as the rule above allows. A mechanical commit that the core change does not
  need comes after it. For example, edit a file under its old name in the core commit and rename it
  in a later commit. A mechanical commit that the core change builds on stays before it, for example
  a signature change that the new code calls.
- **Tests go with the change they verify.** A test that covers a separate concern gets its own commit.
- **Documentation comes last**, because it describes the final state.
- **Size.** Aim for a commit that a reviewer reads in one sitting, as a guide about 10 files and 300
  changed lines. A mechanical commit may be larger.
- **A file may span several commits.** Split it by hunk when its hunks serve different points.

Write the plan to a scratch file outside the repository: for each commit, the subject, the files or hunks, and one
line on why it stands alone. The plan keeps a long series consistent across many steps.

- Review mode: continue without approval.
- Author mode: show the plan and wait for approval. The author can see a wrong grouping in the plan,
  and adjusting the plan costs much less than regrouping 30 commits.

The user may state a granularity in the request, for example "at most 10 commits". It overrides the
size guide. The report commit of review mode does not count toward it.

### 3. Create the branches and the worktree

```bash
git branch <source>_review_base <base>
git worktree add -b <source>_review_head <worktree dir> <source>_review_base
```

Put the worktree into the directory that holds the other worktrees of the repository, as listed by
`git worktree list`. Without other worktrees, use the parent directory of the main checkout. Name the
directory after the review head branch, with `/` replaced by `_`. If a branch or the directory exists
already, ask the user before choosing another name or deleting anything.

In review mode, check that the source has no report file: `git cat-file -e <source>:REVIEW.md` must
fail. If the file exists, ask the user for another name and use it in place of `REVIEW.md` below.

### 4. Build the commits

Work in the new worktree. Before the first commit, decide whether to check compilation:

- Find the compile command of the project in its instructions or build files. A fresh worktree has no
  build output, so its first build is slow.
- If compiling the affected code takes about a minute or less, check each commit.
- If it takes longer, skip the check in review mode. In author mode, tell the user how long a check
  per commit would take and let them decide, because colleagues may check out any commit of the
  merge request.

Then build one commit after the other:

1. Stage the state of the commit. `git add -p` and `git rebase -i` need a terminal, so build the state
   non-interactively:
   - Whole file added or changed: `git restore --source=<source> --staged --worktree -- <paths>`
   - Whole file deleted: `git rm -- <paths>`
   - Rename: `git mv <old> <new>`, plus the edits the rename forces.
   - Part of a file: start from the file as it is in the worktree, and use the source version as the
     reference. Apply only the hunks of this commit, then `git add` the file.
2. Compare `git diff --cached --stat` with the plan.
3. If you check compilation, compile now. When it fails, fix the commit, for example by moving a
   missing piece into it. A commit that cannot compile without breaking its point is acceptable;
   note it for the report.
4. Commit.

Follow the commit message convention of the repository. Read it from the commits of the source branch
and from the instructions of the repository, for example CLAUDE.md or CONTRIBUTING. If the
convention needs a ticket number and the branch name does not contain one, ask. Write the body for the
reviewer:

- Say why the change is needed and what it does, when the subject alone does not say it.
- State a reason only when the code, the source commit messages or the ticket show it. A wrong reason
  misleads the reviewer more than a missing one.
- Say that a mechanical commit changes no behavior.
- Say that a commit does not compile on its own, if you know it, so a reviewer does not chase the error.

### 5. Verify the series and report

Verify the series before adding the report commit, so that a leftover can still go into the commit
it belongs to:

1. `git diff --quiet <source> HEAD` must succeed. If it fails, `git diff --stat <source> HEAD` lists
   what is missing. Assign each leftover to the commit it belongs to. Do not add a catch-all commit.
2. `git log --merges <source>_review_base..HEAD` must print nothing.

The report contains:

- the base commit and why it is the base
- the worktree path and the two branch names
- an overview of the whole change in a few sentences, then the commits in order, each with its
  short hash, its subject and its `--shortstat`, marking the mechanical commits a reviewer can skim
  and the commits with the core logic
- the result of the tree comparison, and the commits that are known not to compile or were not checked.
  In review mode, the tree comparison result is that the review head matches the source tip apart
  from `REVIEW.md`.
- in author mode: that the overview can serve as the description of the merge request
- how to remove the review branches afterwards: `git worktree remove <worktree dir>` and
  `git branch -D <source>_review_base <source>_review_head`

In author mode, give the report to the user.

In review mode, add the report as the last commit of the review head:

1. Write the report in Markdown to `REVIEW.md` at the root of the worktree, `git add` it and commit.
   The commit message follows the convention of step 4.
2. Check the invariant: `git diff --name-status <source> HEAD` must list `REVIEW.md` with status `A`
   and nothing else.
3. Give the report to the user and say that it is also the last commit of the review head.
