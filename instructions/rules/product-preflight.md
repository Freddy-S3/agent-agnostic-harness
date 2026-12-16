# Product preflight

Read before building or materially changing an application feature, dashboard, queue, notification, or scheduled workflow.
Use the relevant checks below before choosing the implementation, not only when polishing it.

## Start with the use, then walk the lifecycle

1. Describe the user moment: who, when, device or context, the first thing they need to see, and the next action.
2. Walk one representative item through source, admission, priority, display, action, expiry and later retrieval.
   Use the source's event time, not the time the app found or updated it, when freshness drives the decision.
   Design refresh timing backward from when the result needs to be ready; budget for upstream work and delivery.
3. Separate the active work view from history.
   Decide what is hidden, what is retained elsewhere, and what is permanently deleted.
   Handle unknown, empty, stale and failed inputs explicitly, without filling gaps with invented data.
4. Preview a changed rule on real data before rollout.
   Check the visible count, what will disappear, whether saved actions survive, and what an empty view means.
   Tell Freddy if the default view will materially change; do not wait for him to discover it.

## Make the right decisions visible

Choose sensible, reversible defaults yourself.
If intent is unknown and the choice materially changes what people see or keep, affects access or cost, or is hard to reverse, bring a recommendation and the smallest useful decision before committing to it.
Do not turn this into a questionnaire when real usage, prior preferences, or a quick prototype already resolves the choice.

## Verify through the actual entry point

Try the primary action, a boundary or failure, and retrieval after an item leaves the active view.
For scheduled flows, distinguish a configured schedule, a manual run, and a witnessed scheduled run that reached the live destination.
Where practical, leave the last verified data visible on failure and make recovery clear.

## Why this exists

A dashboard initially showed 30 useful entries, then hid all of them when a strict age rule was applied without first checking timestamp coverage.
A refresh time had also been chosen before confirming when the user actually looked at the board.
The transferable fix is to model the user's workflow and preview data effects; the particular ages and times are not defaults for other projects.
