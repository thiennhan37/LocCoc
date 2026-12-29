# Personal memories calendar

The profile opens a monthly calendar containing the signed-in user's own posts. Each day uses its newest post as the thumbnail. Tapping opens the day's posts in reverse creation order. The calendar groups creation timestamps by the device's local date and provides pull-to-refresh, loading, retry and empty states.

The calendar follows every cursor of the authenticated feed, filters entries by owner ID and sorts the retained posts by creation time. Calendar pagination is independent of Home. The separate Moments gallery uses the private `/moments` API. [Post and Moments API](post-service.md)
