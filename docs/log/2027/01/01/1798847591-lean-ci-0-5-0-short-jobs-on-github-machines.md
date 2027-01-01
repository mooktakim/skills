# 2027-01-02 lean-ci 0.5.0: short jobs on GitHub machines
- Goal: the user asked the skill to suggest GitHub's own machines for the quick CI jobs, such as `choose` and `CI gate`.
- Why: in the first project, with 4 shared self-hosted slots, `choose` waited 7.4 minutes and the gate 4.1 on average, for under a minute of work each. On GitHub's machine `choose` began after 2 seconds.
- Changed: `references/github.md` has the advice, how to measure the wait, and what to check first (paid minutes in a private repository, Ruby, secrets). The survey and the check run of `SKILL.md` point to it, and the template says to keep those 2 jobs there.
