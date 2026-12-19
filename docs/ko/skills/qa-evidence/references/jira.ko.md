> 한국어판: 원본은 [skills/qa-evidence/references/jira.md](../../../../../skills/qa-evidence/references/jira.md)이고, 설치되는 것도 원본이다. 이 파일은 읽기용이다.

# Jira에서 쓰기

## 도구

Atlassian MCP 기준으로 필요한 도구는 다섯 개다. 한 번의 ToolSearch로 함께 불러온다.

- 접근 가능한 사이트 조회 (`cloudId` 얻기)
- 이슈 조회
- 댓글 등록
- 가능한 전환 목록 조회
- 전환 실행

도구 이름과 파라미터 이름은 연결된 MCP 서버마다 다를 수 있다. 불러온 스키마를 따르고 추측하지 않는다.

## 체크박스 댓글 (ADF taskList)

마크다운으로 쓰면 체크박스가 아니라 글자로 보인다. `contentFormat: "adf"`로 `taskList`를 쓰고 항목은 모두 `DONE`이다. `localId`는 노드마다 고유하면 된다.

```json
{
  "type": "doc",
  "version": 1,
  "content": [
    {"type": "paragraph", "content": [{"type": "text", "text": "QA 진행한 내용 공유드립니다."}]},
    {"type": "heading", "attrs": {"level": 4}, "content": [{"type": "text", "text": "QA 체크리스트"}]},
    {"type": "taskList", "attrs": {"localId": "list1"}, "content": [
      {"type": "taskItem", "attrs": {"localId": "t1", "state": "DONE"}, "content": [
        {"type": "text", "text": "주문을 취소하면 재고가 원래대로 돌아간다"}
      ]},
      {"type": "taskItem", "attrs": {"localId": "t2", "state": "DONE"}, "content": [
        {"type": "text", "text": "이미 출고된 주문은 취소가 막힌다"}
      ]}
    ]}
  ]
}
```

`taskItem`의 content는 inline(text) 노드다. paragraph로 감싸지 않는다.

ADF 등록이 실패하면 마크다운으로 우회하지 않는다. 먼저 이슈의 댓글 목록을 다시 읽어 실제로 등록되지 않았는지 확인한다(응답만 실패하고 등록은 된 경우가 있다). 등록되지 않았으면 오류 메시지를 보고 ADF를 고쳐 한 번만 다시 시도하고, 또 실패하면 멈추고 사용자에게 알린다.

## 전환

전환 목록을 받아 QA 완료에 해당하는 이름을 찾는다. 이름은 팀 워크플로마다 다르다(예: `QA Completed`, `QA 완료`). 후보가 하나로 좁혀지지 않으면 목록을 보여 주고 고르게 한다. 워크플로마다 현재 상태에서 갈 수 있는 전환이 다르므로 ID를 저장해 두고 재사용하지 않는다.
