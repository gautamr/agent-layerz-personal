# Security policy

This layer ships hooks that run scripts on the machines of people who stack it, and permission
rules their coding agents inherit. A flaw in either is a security problem.

## Reporting a problem

Report it privately through GitHub:
[Report a vulnerability](https://github.com/gautamr/agent-layerz-personal/security/advisories/new).
Do not open a public issue or pull request for it.

Please include what you found, the file and release it is in, and how to reproduce it. You can
expect an acknowledgement within 72 hours, and a fix or a plan within 14 days. Reporters are
credited in the advisory unless they prefer otherwise.

A problem in `alz` itself (how layers are fetched, merged or written) belongs to
[agent-layerz](https://github.com/gautamr/agent-layerz/security).

## Supported releases

Only the latest release gets fixes. Repositories move to it by changing the tag in their
`layer.yaml` and running `alz build`.

## What is in scope

- A hook script that can be made to run something other than intended, read a secret or a file
  outside its purpose, or fail open.
- A permission rule that loosens what a repository would otherwise deny.
- An instruction, skill or agent that tells agents to expose secrets or bypass review.
- Personal data, credentials or client information committed anywhere in the history.
