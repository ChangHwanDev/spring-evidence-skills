---
name: explain-html
description: Turns work in progress (a change, a design, a spec, a bug cause) into a single HTML page built around inline SVG diagrams, so that the flow and the reasons behind decisions are visible without opening the code. Creates a local file only and uses no external resources. Use for requests such as "put this together as html", "explain it with diagrams", "make a document for review", "make the spec easier to read" ("html로 정리해줘", "그림으로 설명해줘", "리뷰용 문서", "스펙 보기 쉽게").
argument-hint: "[target: branch, WORK-SPEC path, topic]"
---

# Explain HTML

Documents that summarize work are usually filled with text, tables and code blocks. The writer knows the context, so it looks sufficient, but the reader has to piece together "when does this run", "why this approach" and "how does the value change" from sentences. That cost is what keeps people from reading the document. The purpose of this skill is **to let the reader understand the flow and the reasons behind decisions through diagrams, without opening the code**.

**Two things to keep**

1. **Create local files only.** Do not use external publishing tools such as Artifact. Work documents contain internal code and designs, and external publishing is itself a leak path.
2. **Do not reference external resources.** No CDN scripts, no web font links, no remote images. The file must open as is offline, and an internal document must not send requests outside. So draw diagrams directly as inline SVG (do not use mermaid, because it needs a CDN).

**Output language.** Write everything the user reads (reports, documents, questions) in the language the user writes in. If the invocation has no text, follow the language of the spec, the issue or the recent commit messages. Translate the headings, labels and verdict words (`HOLDS`, `CONFIRMED`, `N/A` and so on) of the templates below into that language too. Keep `STALE` and `PARTIAL` as they are. When handing work to a subagent, tell it this language. WORK-SPEC headings are the exception: they follow the heading table in `spec-plan/references/workspec-template.md`. Code, comments and test names follow the repo's existing conventions. If a document made by another skill is in another language, match the headings and marks named here by meaning.

## 1. What, and for whom

Decide the target. For a branch change it is `git diff`, for a design a working document such as WORK-SPEC, for a specific feature its source. If context has built up in the conversation, use that first and read only what is missing.

The diagrams depend on the reader.

- Developers only: code structure, data flow, decision rules
- Planners and QA included: put the business flow, screen navigation and reasons behind decisions first, and the code structure later. Add a simple explanation to a technical term when it first appears
- If you do not know: business language at the front, more technical detail toward the back. The point still gets across if the reader stops early

## 2. Split into sections

For **problem solving**: what happens (symptoms, conditions to reproduce) / cause / options ruled out first / chosen option / what changes / what we accept / implementation / what is left

For **building a feature**: requirements (close to the original text) / confirmed policies and design decisions / data structure / how it flows / affected area / what was modified / open decisions / deployment checklist

If neither fits, make a new outline that fits the content. But **keep "rejected options" and "open decisions" wherever possible.** What a later reader wonders about most is "why didn't they do it that way", and without an answer the same discussion repeats.

When showing a WORK-SPEC, match the skill flow of this repo: File changes (with the Basis column), Ownership and dependency direction, Queries and indexes (EXPLAIN (design) and EXPLAIN (after build)), Decision log. The original is the markdown spec, and the HTML is a copy for viewing. If a decision changes, fix the spec and generate the HTML again.

## 3. Diagrams first, less text

| What you want to explain | Diagram |
|---|---|
| Time order, steps | Horizontal pipeline. Label each step with when it runs |
| Branching, isolation | Forked flow. If one side keeps running when the other fails, separate them visually |
| Comparing options | Candidate cards side by side, with the rejection reason inside the card |
| Table relations | Relation diagram. Join keys on the connecting lines |
| Decision rules | Input state, decision, result. Put in **real example values** |
| Before and after | Left and right contrast. Before on the left, after on the right. Accent color only on what changed |
| Transaction, lock order | Vertical sequence. Mark the commit point and lock acquire and release with dots |

Use real values instead of abstract labels. `PENDING → SHIPPED` reads faster than `fieldA → fieldB`. Once a diagram is in, delete sentences that repeat it, and keep only what the diagram cannot say (exception conditions, reasons, cautions).

Do not paste the full code. Quote only the few key lines and point to the rest with `file:line`. The test for including a line is "is the diagram impossible to understand without seeing this line".

## 4. SVG and skeleton

The skeletons and coordinate calculations per diagram are in `references/svg-recipes.md`, and the CSS tokens and dark mode are in `references/template.html`. Read them before drawing a new diagram, and start the skeleton by copying the template. Put the document's language code (`ko`, `en`) in `__LANG__` of the template.

- Set a `viewBox` and set the width with CSS `max-width:100%`
- Font size 13 to 15. SVG has no automatic line wrapping, so split lines with `<tspan>`
- Use CSS variables for colors (`var(--accent)`, `var(--warn)`, `var(--ok)`). Use the accent color for flow and structure, the warning color for problems and rejections, and ok for confirmed and passed
- At most 5 to 7 concepts in one diagram. If there are more, split it in two

## 5. Save

- Location: `${EXPLAIN_HTML_DIR:-$HOME/explain-html}/{issue key or topic}/`. Do not put it inside the repo
- Name: `UPPERCASE-HYPHEN.html`, so that the file name alone tells which work it is (for example `ORDER-CANCEL-STOCK-RESTORE.html`)
- After saving, give the absolute path

## 6. Final check

- Is there still a section with only text and no diagram
- Do a diagram and the sentence right below it say the same thing
- Is there a section that answers "why this approach"
- Are there external links, CDNs or remote images (check with `grep -nE "https?://" {file}`)
- Does SVG text disappear into the background in dark mode, and are diagrams cut off when the window is narrowed. If there is a headless browser, check with a screenshot

## What this does not do

- External publishing, CDNs, chart libraries
- Pasting the full code
- Decorative diagrams with no content
- Fixing the original (spec, code) only in the HTML

## Why it works this way

- When specs and review results get long, markdown cannot be taken in at a glance. So the original stays in markdown, and diagram-centered HTML is made only when a person is going to look at it. `docs/index.html` in this repo is made on the same principle (generated from the original, no external resources)
- External resources are banned so that a document containing internal code and designs does not send a request outside the moment it is opened
