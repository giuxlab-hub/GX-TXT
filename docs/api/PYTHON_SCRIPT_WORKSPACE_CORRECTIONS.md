# Python Script Workspace lifecycle corrections

P011-bis retains the existing Script Registry, Source Tabs, Source Surface and managed Job owners. Find Escape resolves the current live Source surface at the keypress instead of retaining a widget destroyed by tab replacement.

After an explicitly confirmed Registry deletion succeeds with the original source SHA and Session guards, the Source Tabs owner retires only tabs and their Notes projections matching the captured reference, normalized Registry origin and Session token. It verifies that the original Registry owner is absent. Other drafts, registered owners and historical snapshots remain outside that retirement. A new draft is mounted before the editor refreshes its baseline; Delete Cancel and failed Registry deletion do not retire tabs. No extra Registry mutation occurs.

The original Python bdb adapter keeps its existing sideband polling active in nested admitted source calls, including Continue without breakpoints. Pause remains cooperative at Python trace events; ordinary breakpoint/step semantics, token/source identity and managed lifecycle remain with their original owners. Manage Imports status renders duplicate statements as human text and retains original parser, no-op and Apply/Undo guards.

These implementation notes are not independent acceptance evidence. Every reproduced audit defect requires a frozen-source GUI/TECH/SCI disposition, including terminal debugger locks and noncurve parameter Dataset Preview admission. P20 Run-plan is owner-resolved and excluded from new repairs.

Project Debug breakpoint locks are tracked for every exact Source widget generation visited by the pane. Terminal completion retires all of that pane's locks, including files that are no longer active. Closing an active owned Job requests its original cancellation and retains locks until public Job inspection confirms a terminal state. A bounded uncertain cancellation preserves the locks and reports the uncertainty; destroyed/recreated widgets do not receive a stale unlock. Native Source Surface and bdb keep breakpoint and immutable-snapshot authority.


The public debugger inspection includes additive `job_state` from the managed
Job record, distinct from the native debugger `state`. Source breakpoint locks
remain active while either the native debugger or the managed Job is active,
including native COMPLETED with managed FINALIZING. Terminal closure releases
all visited owned Source surfaces; a late retired-pane callback cannot unlock a
surface currently held by another active pane. Existing authentication, source
SHA checks and cancellation ownership remain authoritative.
