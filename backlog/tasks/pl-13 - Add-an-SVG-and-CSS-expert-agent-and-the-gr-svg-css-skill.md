---
id: PL-13
title: Add an SVG and CSS expert agent and the gr-svg-css skill
status: Triage
assignee: []
created_date: '2026-12-06T05:41:00Z'
labels:
  - skill
  - agent
dependencies: []
ordinal: 12000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
The owner wants world-class SVG and CSS help in every project: hand-authored SVG illustration and gentle animation without JavaScript, robust responsive CSS that is never clipped from 320 px to large desktops, and motion that respects users. Trigger: in a client project a nav row clipped on phones went unnoticed, and the owner asked how far SVG and CSS alone can go for animation (a fish tail sway, swaying plants). The skill holds the method; client layers add their brand rules on top.

Related: the owner deferred a broader UI/UX reviewer skill ("will go later"). Criterion 5 and its viewport-matrix script are that skill's natural first piece, so the two must not duplicate: build the matrix script so the future UI/UX reviewer can reuse it.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 gr-svg-css covers SVG: viewBox and coordinate systems, paths and curves, groups and transforms with correct pivots (transform-box, transform-origin), gradients, clipPath and mask, symbol and use, accessible SVG (title, role, aria-hidden for decoration), and optimisation (SVGO, precision)
- [ ] #2 It covers SVG animation with a decision table for CSS keyframes vs SMIL vs the Web Animations API: what each can do, Safari gaps (CSS d-path animation), path morphing limits, motion along a path, and fake variety through staggered durations
- [ ] #3 It covers modern CSS: cascade layers, custom properties and design tokens, grid, subgrid and flex, container queries, logical properties, fluid type with clamp(), :has(), nesting, view transitions and scroll-driven animation with fallbacks; every feature checked against Baseline before use
- [ ] #4 It covers motion rules: prefers-reduced-motion, WCAG 2.2.2 pause for motion over 5 s, 2.3.3, compositor-only properties (transform, opacity), and will-change used sparingly
- [ ] #5 It covers responsive verification: a viewport matrix (320, 360, 375, 390, 412, 430, 768, 1024, 1280, 1440, 1920, 2560), both colour themes, 200% zoom and the longest real text, and ships a Playwright script that screenshots the matrix and fails on any element whose content overflows its box or a page wider than the viewport
- [ ] #6 Agent svg-css-engineer builds with the skill; the existing design-review agent uses the skill's checklist and the matrix script for its verdicts
- [ ] #7 Trigger evals for the skill as PL-7 requires, plus three behaviour evals: rotate a part around the right pivot, fix a clipped nav row, keep reduced motion honoured
- [ ] #8 Released in a layer version with a CHANGELOG entry
<!-- AC:END -->
