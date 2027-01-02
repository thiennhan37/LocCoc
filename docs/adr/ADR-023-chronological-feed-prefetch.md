# ADR-023: Chronological feed with bounded image prefetch

Date: 2026-11-18. Status: accepted by the user's newest-first clarification.

The physical phone still waits for each image after the preview change. The
mobile controller has no lookahead downloads. Existing own/friend/unseen ranking
also interrupts chronology, particularly for seeded photos with different capture
and upload dates.

Order the complete authorized feed by `coalesce(captured_at, created_at) DESC,
id DESC`. Seen state remains informational and never changes this order. Keep
`createdAt` in responses and add `capturedAt`; mobile displays capture time when
available. Snapshot exclusion still uses insertion/creation time, so newly
published records wait for refresh. A versioned cursor uses the same capture-time
key as SQL; old ranked cursors fail with 400 and mobile restarts traversal using
its existing recovery behavior. This supersedes ADR-009's ranking decision.

After a feed page arrives, mobile asynchronously warms the current and next two
images using its session-scoped preview cache. Only one batch of at most three
background requests runs at a time. Rapid swipes update the desired window;
completion follows the latest window. Errors do not fail metadata or mark posts
seen. Refresh/disposal stop stale work from scheduling further downloads. Start
metadata pagination four posts before the loaded boundary.

No batch media endpoint, persistent image cache, public storage access or relaxed
friend/block checks is introduced. Each uncached image still uses an authenticated
request; lookahead starts it before the user reaches the image. Backend and mobile
must both be updated to apply the complete change.

2027-01-02 follow-up. Home reuses its 30-second notification timer to check
the authorized first page while visible. Post creation emits no Kafka event
for notification-service. Rechecking at the top keeps the reader's page
stable and avoids stitching together incompatible snapshot cursors.

2027-01-02 realtime follow-up. Publish post.created after activation commits.
Chat verifies current access before sending a feed:new hint over the existing
authenticated socket. Home shares one foreground connection with Chat and
fetches the authorized first page on hints and reconnects. Keep the 30-second
check for missed events and defer changes while reading older cards.
