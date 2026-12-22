# WORK-SPEC template

One page, about 80 lines at most. Delete sections that do not apply, and leave no empty tables. If it does not fit, first cut what the code will show anyway. If it still does not fit, the work is probably two features, so propose splitting it.

Skills, agents, scripts and hooks find sections by heading, so do not change the headings. `scope-check.sh` and the edit scope hook read only `File changes` and `파일 변경 목록`.

Write the spec in the language the user writes in. A Korean spec uses the Korean headings, and a spec in any other language uses the English headings. Do not mix the two sets.

| English heading | Korean heading | When |
|---|---|---|
| `Decision log` | `결정 기록` | Always |
| `Open decisions` | `미확정 결정` | Only until the user answers. Then delete it |
| `File changes` | `파일 변경 목록` | Always |
| `Risks and cautions` | `리스크와 주의` | When there are any |
| `Test strategy` | `테스트 전략` | Always |
| `Deployment order` | `배포 순서` | When there is DDL, or services have to go out in order |
| `Out of scope` | `범위 밖` | When something related was left out |

## The spec

Keep the `> Issue:` line (`> 이슈:` in a Korean spec). When there are several specs, it is matched with the issue key of the branch.

```markdown
# Work spec: {feature}

> Issue: {issue key or none}
> Based on: {path to req.md, or "spoken requirements" followed by the original text}

## Decision log

| # | Decision | Why, and what was rejected | Source |
|---|---|---|---|
| D1 | {decision} | {one line} | user / default / implementer's call |

## File changes

| File | Change | Basis |
|---|---|---|
| {path} | {one line. Start with "new:" for a new file} | {requested / D1 / what breaks without it} |

## Risks and cautions

- {a pitfall found in the code, with where it is}
- {a known risk that is left as it is, and what happens when it hits}

## Test strategy

- {input or situation} → {result to observe}

## Deployment order

- SQL: `WORK-SPEC-{feature}.sql`. {what it adds or changes}. {before or after the code, and what happens if the order is wrong}

## Out of scope

- {what was left out and why}
```

- **One file per row, with its full path from the repo root.** The scope check and the edit hook read one path per row, so a second path in the same row gets blocked
- File changes lists product files only. Test files belong to Test strategy
- Every line of Test strategy is required. Include the existing behavior that this change could break, and the boundary, repeat, concurrent and failure cases that really apply
- Decision numbers are not reused. A decision made during implementation gets the next number

## The SQL file

Create `WORK-SPEC-{feature}.sql` only when there is DDL, or an execution plan to keep. Leave out the part that does not apply.

```sql
-- DDL: apply {before/after} the code
{DDL}

-- EXPLAIN: {mapper id or method}
-- design: type={type} key={key} rows={rows}
-- after build: {the same fields, or why it could not be run}
-- bind values: {values used}
{SQL}
```

The file is a design document and is not committed. If the team needs the DDL in the repo, the user decides where it goes.
