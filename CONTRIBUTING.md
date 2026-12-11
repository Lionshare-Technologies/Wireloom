# Contributing to Wireloom

Wireloom is a fork of NetNewsWire with its own goals. NetNewsWire's contribution rules do not apply here. In particular, NetNewsWire does not accept AI features; Wireloom has them, and that is why it is a separate project.

## How Wireloom is developed

So far, most of Wireloom's code, tests and documentation have been written with AI assistance (Anthropic's Claude), working from a plan the project owner sets. That may change as the project grows. Whatever tools are used, the owner reviews the work, builds and tests it, and approves every design before it goes in, and is responsible for everything that is merged.

Contributions written with or without AI help are welcome on the same terms: you are responsible for every line, and it must meet the same standard as hand-written code.

## Before you start

Open an issue first, describing the bug or the change. Wait for a reply before writing a large change: the plan in `Technotes/WireloomPlan.md` may already cover it, or rule it out.

## What a pull request needs

- It builds with no warnings. The project treats warnings as errors and uses Swift 6 strict concurrency.
- `swiftlint lint --strict` passes.
- Both test plans pass. `buildscripts/wireloom-verify.sh` runs lint and both, as CI does.
- New behaviour has tests where it can. Clustering changes must keep the fixture precision and recall tests passing.
- It follows the [coding guidelines](Technotes/CodingGuidelines.md) and `CLAUDE.md`. No force unwrapping.
- It says in the description whether AI tools were used.

## Keeping the fork mergeable

`main` mirrors upstream NetNewsWire. Wireloom's work lives on the `wireloom` branch, which is the repository's default branch, so pull requests target it. The repository is still linked to NetNewsWire as a GitHub fork, so when opening a pull request check that the base repository is `friedITguy/Wireloom`, not NetNewsWire.

- Put new code in new files and packages (`Modules/StoryKit`, `Modules/StoriesDatabase`, `Shared/Stories/`) where you can.
- Change existing NetNewsWire files as little as possible, and mark Wireloom changes there with a `Wireloom:` comment.
- Do not propose Wireloom changes upstream unless they would make sense for NetNewsWire on its own terms.

## Words and labels

- The one-sided coverage feature is called **Coverage Gaps**, everywhere.
- Do not name or compare Wireloom with other news apps in the app or its documentation.
- Changes to the starter list of lean labels (`Shared/Stories/SourceLeanSuggestions.json`) need a note on anything debatable and the owner's approval. See `Technotes/SourceLeanSuggestions.md`.
- User-facing text: plain words, short sentences, nothing the code does not do.

## Code of conduct

By taking part you agree to follow the [Code of Conduct](CODE_OF_CONDUCT.md).
