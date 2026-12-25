---
description: "Turn exported design screens into spec intake files, one per screen, with every field and state mapped or asked about."
argument_hint: "<context> <screens folder>"
---
Run the design intake for context $ARGUMENTS.

1. Read the project's spec profile and the gr-spec and spec-from-design skills.
2. Have the designer write one intake file per screen in `specs/<context>/screens/` from the
   exported images, PNG first. Use a design tool's MCP server only when the profile allows it,
   one frame at a time.
3. Add every open question to the profile's register with a `[NEEDS CLARIFICATION]` marker, and
   ask the owner in batches of three to five, each with options and a recommendation.
4. Report: screens covered, fields with no requirement yet, fields with no source yet, open
   questions. Gate 1 (design ready) passes when every field and state has a meaning, a source,
   and an existing requirement ID, `needs requirement`, or a clarification marker. Record the
   gate line in the parent task's notes (gr-spec §5).
