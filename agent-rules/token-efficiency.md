# Token efficiency

Every turn resends the whole context, so take fewer turns and keep the context small.

- Run independent reads, searches and commands together in one turn.
- Limit output before it reaches you: search first, then read only the lines you need. If a command may print more than about 5,000 tokens, send it to a temporary file and search that.
- Don't reread a file that is still in context and hasn't changed.
- Don't poll with `sleep` loops or repeated status checks. Use a wait or watch tool, or one blocking command with a timeout.
