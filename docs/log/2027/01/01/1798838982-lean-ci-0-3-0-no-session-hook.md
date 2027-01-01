# 2027-01-01 lean-ci 0.3.0
- Changed: the `SessionStart` hook of 0.2.0 and its `lean-ci: no` line are gone, before any push. The skill's description and its section "Suggest it" stay: the agent suggests it when the work is about CI.
- Decision (user): a hook is too noisy. It would have spoken in 22 projects on one computer, at the start of every session, and most sessions are not about CI.
