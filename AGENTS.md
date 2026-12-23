# CoD research on effects and composition

## Preparing pull requests

- The CoD design mainline’s main chat and side chats use this repository’s
  local primary working tree by default to prepare and update pull requests.
  Coordinate branch switches across chats and preserve any work in progress.
  Check out the PR branch there, commit and push the changes, then return to
  `main` at handoff when safe. Use Git revision queries for read-only review.

## Framing papers and related discussions

Lead with the computer science question about CoD’s design. Use the business
example to motivate the question, test a claim or exhibit a counterexample.
The contribution should remain clear if the reader replaces the example
with another application.

- In the abstract, state the question, the mechanism or proposed answer and
  what the paper establishes.
- In the conclusion, state the result, its assumptions and limits, and what
  remains open. Distinguish a design proposal, an argument and an observation
  from a running implementation.
- In related issues and pull requests, name the design question or technical
  change in the title and opening paragraph. Explain which claim is at stake
  and what evidence would settle it. Keep application details with the
  motivating case, reproduction steps or verification results.

For example, ask how a library can compose independently authored actions and
preserve their invocation requirements. Use a shipment trace to show when the
second action runs or which failure reaches the caller.

For generic calls, name the [judgment](https://github.com/e-wrks/cod-lang/blob/ae9b61ecb8939acba95f95d553457a84fd7d4e83/docs/Glossary.md#generic-calls-and-implementations)
and the parameters that may vary. A successful call on one owner need
not justify replacing a callable promised for two independent owners.
When comparing calculi, say what is being rewritten and which observations
an equivalence preserves. Distinguish constraint reduction, a fallback
implementation and a decision by an invoked operation to retry.

## Rendering mathematics in papers and documentation

- Aim for readable [GitHub Markdown](https://docs.github.com/en/get-started/writing-on-github/working-with-advanced-formatting/writing-mathematical-expressions)
  and a correct PDF from the same source. Use `$...$` for inline math and
  put each `$$` delimiter on its own line for display math. Leave a blank
  line before and after the display.
- Prefer notation both renderers support. For a named function followed by
  parentheses, `\mathrm{extract}(v,p)` avoids GitHub’s rejection of
  `\operatorname{extract}(v,p)`. Check the GitHub preview when possible,
  especially for new macros, multiline equations and formulas in lists.
  If a workaround changes the meaning or breaks the PDF, preserve the
  mathematics and report the GitHub limitation.
- **Correct PDF rendering is required.** When adding or changing mathematics
  or its layout, generate the PDF from the Markdown and visually inspect the
  affected pages, including page breaks. Check that every expression is
  complete and legible, with correct indices, alignment and line breaks.
  Fix raw TeX, missing glyphs, clipping and overlaps before handoff. A
  successful build or a clean GitHub preview alone cannot establish this.

## PDF appearance

Use only black, white and shades of gray throughout every PDF, including
links, figures, tables and code. Underline links and use labels, line styles
or patterns to distinguish data. Check the rendered pages for color and
legibility.
