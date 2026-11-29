# Drill results (actual)

## Drill 1: manual `kubectl scale` on prod
- Expected: OutOfSync, then restored from Git, drift time recorded.
- Actual: prod scaled 2 -> 5 by hand, restored to 2 in **1.2 s** by self-heal. PASS.
- Proof: Argo CD events show `Synced -> OutOfSync`, `Initiated automated sync`, `OutOfSync -> Synced` within the same second.
- Note: my polling script reported `seen_OutOfSync=no` because heal finished faster than the 0.5 s poll. Argo CD events are the ground truth, not the poll.
