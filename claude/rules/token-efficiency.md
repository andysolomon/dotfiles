# Token efficiency

Every turn resends the whole context, so spend fewer turns and keep the context small.

- Set `model` on every Agent call. Searching, log reading and web lookups: `Explore`, which runs on Haiku. Clear-spec coding, bulk edits and test runs: `sonnet`. Use a bigger model only when the subagent has to make judgment calls.
- Keep each Haiku task small enough to stay under 100k tokens of context. Above that, Haiku costs 5x more.
- Send independent reads, searches and commands together in one turn.
- Don't reread a file that is still in context and hasn't changed.
- Don't wait with `sleep` or `until` loops. Run the command in the background and let its completion notify you. For CI and other outside work, use a watch tool if there is one.
- Main conversation: run commands that may take over 4 minutes in the background.
- Subagents: your prompt cache expires after 5 idle minutes, even while a background command runs. Split commands that may take over 4 minutes, or return them to the parent to run.
