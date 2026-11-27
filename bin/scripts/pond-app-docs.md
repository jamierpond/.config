# `<app> docs`: each pond tool documents itself for agents

Jamie's instructions for coding agents used to carry a hand-written section for
each of his tools (ct, dv, iac, screencap, codehealth, lockstep), which went
stale whenever a tool gained a command. Each tool now prints its own agent
documentation with `<app> docs`, and `~/.config/bin/scripts/pond-app-docs`
gathers them into the file his agent instructions import.

## What `<app> docs` must do

- Print Markdown to stdout and exit 0. No colour codes, no pager, no terminal
  needed, nothing started or changed, and it works when the app is not running.
- Start with one line `## <app>: <what it is for, in a few words>`. Use `###`
  for any heading below it.
- Write for a coding agent that has never seen the tool: when to reach for it,
  each command an agent should use with one real example, what it prints, and
  its exit codes. Leave out commands only a person uses.
- Stay under about 80 lines. Plain whole sentences; no label sentences.
- The text lives in one Markdown file in the tool's repo (`docs/AgentDocs.md`)
  that the build puts inside the program, so the docs and the program cannot
  drift apart. `<app> help` mentions `docs`.
- A test checks that `<app> docs` prints that file and starts with the `## <app>:` line.

## Adding a tool

Give it a `docs` command as above and add its name to the list in
`~/.config/bin/scripts/pond-app-docs`.
