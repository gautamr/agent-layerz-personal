# Sources

Read this when you need to know why the skill makes a choice, or to check it is still current.
All sources were read on 2026-12-25.

- B. Böckeler, "Understanding Spec-Driven Development: Kiro, spec-kit, and Tessl",
  https://martinfowler.com/articles/exploring-gen-ai/sdd-3-tools.html.
  - Gives the three levels: spec-first, spec-anchored and spec-as-source.
  - Names the failure modes this skill guards against: oversized flows for small work, review
    burden, and agents ignoring specs.
- OpenSpec, https://github.com/Fission-AI/OpenSpec.
  - The source of living capability specs, change folders with ADDED, MODIFIED and REMOVED deltas,
    and archiving.
  - Its guidance for existing code is to write specs only for the areas a change touches.
- Thoughtworks Technology Radar, OpenSpec (Trial), https://www.thoughtworks.com/radar/tools/openspec.
  Also spec-driven development (Assess) and AI-driven documentation sprawl (Caution),
  https://www.thoughtworks.com/radar/techniques.
- GitHub Spec Kit, https://github.com/github/spec-kit.
  - The source of the [NEEDS CLARIFICATION] marker and "contracts, then failing tests, then code".
  - What it does not take: the per-feature research, data-model and contracts files, which
    duplicate a published contract.
- Kiro specs, https://kiro.dev/docs/specs/.
  - The source of EARS requirements, the analyze step before design, and tasks traced to
    requirement numbers.
- A. Mavin, EARS, https://alistairmavin.com/ears/.
- Cucumber, BDD and example mapping, https://cucumber.io/docs/bdd/.
- StrongDM, software factory, https://factory.strongdm.ai/. The source of hidden scenarios kept
  out of the builder's sight, and of satisfaction judging.
- S. McDougall, "Spec-Driven Development With LLMs",
  https://www.juststeveking.com/articles/spec-driven-development-with-llms/. A spec needs an
  interface, behaviour, errors, constraints and test expectations, or the model fills the gaps
  with its own defaults.
