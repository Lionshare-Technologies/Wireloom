# StoriesDatabase

Stores Wireloom's stories in one app-wide SQLite file (`Stories.sqlite3`), since a story can hold articles from more than one account.

- `StoriesDatabase`: the tables (`stories`, `storyArticles`, `articleFeatures`, `summaries`, `storiesMetadata`) behind an async API that runs on its own serial queue.
- `StoryProcessor`: an actor that owns StoryKit's `StoryClusterer`, keeps it in step with the database, and hands out `StoriesSnapshot` values for the app to read.

The app's `StoryCoordinator` (in `Shared/Stories/`) feeds it articles.
