# Using it with Jira

## Tools

With the Atlassian MCP you need five tools. Load them together with one ToolSearch.

- List accessible sites (to get the `cloudId`)
- Get an issue
- Add a comment
- List available transitions
- Run a transition

Tool names and parameter names can differ between connected MCP servers. Follow the loaded schema and do not guess.

## Checkbox comment (ADF taskList)

If you write it in markdown, it shows as text, not as checkboxes. Use `taskList` with `contentFormat: "adf"`, and every item is `DONE`. `localId` only has to be unique per node.

```json
{
  "type": "doc",
  "version": 1,
  "content": [
    {"type": "paragraph", "content": [{"type": "text", "text": "Sharing the QA that was done."}]},
    {"type": "heading", "attrs": {"level": 4}, "content": [{"type": "text", "text": "QA checklist"}]},
    {"type": "taskList", "attrs": {"localId": "list1"}, "content": [
      {"type": "taskItem", "attrs": {"localId": "t1", "state": "DONE"}, "content": [
        {"type": "text", "text": "Cancelling an order puts the stock back to what it was"}
      ]},
      {"type": "taskItem", "attrs": {"localId": "t2", "state": "DONE"}, "content": [
        {"type": "text", "text": "Cancelling an order that has already shipped is blocked"}
      ]}
    ]}
  ]
}
```

The content of a `taskItem` is inline (text) nodes. Do not wrap it in a paragraph.

If posting the ADF fails, do not work around it with markdown. First read the issue's comment list again and confirm that it was really not posted (sometimes only the response fails and the comment was posted). If it was not posted, read the error message, fix the ADF and retry only once. If it fails again, stop and tell the user.

## Transition

Get the list of transitions and find the name that means QA done. The name differs by team workflow (for example `QA Completed`, `QA Done`). If it does not narrow down to one candidate, show the list and let the user choose. The transitions available from the current status differ by workflow, so do not store an ID and reuse it.
