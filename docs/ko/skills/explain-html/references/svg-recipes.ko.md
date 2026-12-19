> 한국어판: 원본은 [skills/explain-html/references/svg-recipes.md](../../../../../skills/explain-html/references/svg-recipes.md)이고, 설치되는 것도 원본이다. 이 파일은 읽기용이다.

# SVG 도형 레시피

붙여넣고 값만 바꾸면 되는 뼈대 모음. 좌표를 매번 새로 계산하면 시간이 오래 걸리고 정렬이 어긋나므로, 여기 있는 것부터 고른다.

공통 전제: `template.html`의 `.dg-*` 클래스와 `<marker id="ar">`가 이미 정의돼 있다. `viewBox` 폭은 **880**을 기본으로 쓴다 (본문 폭에 맞음). 높이는 내용에 따라 조절.

## 목차

1. [가로 파이프라인](#1-가로-파이프라인) — 시간 순서, 단계
2. [분기와 격리](#2-분기와-격리) — 한 입력이 두 갈래로
3. [후보 비교 카드](#3-후보-비교-카드) — 왜 이 안을 골랐나
4. [테이블 관계도](#4-테이블-관계도) — 데이터 구조
5. [알고리즘 판정](#5-알고리즘-판정) — 입력→규칙→결과, 실제 값으로
6. [전후 비교](#6-전후-비교) — 바뀐 것만 강조
7. [폴백 체인](#7-폴백-체인) — 순차 시도
8. [좌표 계산 요령](#8-좌표-계산-요령)

---

## 1. 가로 파이프라인

단계가 시간순으로 이어질 때. 각 박스 아래에 **언제 실행되는지** 라벨을 붙이면 이해가 빨라진다.

```html
<svg viewBox="0 0 880 170" role="img" aria-label="수집 시트에서 배송비가 저장되기까지 4단계">
  <defs>
    <marker id="ar" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7"
            orient="auto-start-reverse"><path d="M0,0 L10,5 L0,10 z" fill="var(--rule-strong)"/></marker>
  </defs>

  <!-- 박스 4개: x = 20, 240, 460, 680 (폭 180, 간격 40) -->
  <g>
    <rect class="dg-box-accent" x="20"  y="40" width="180" height="62" rx="8"/>
    <text class="dg-t-hd" x="110" y="66" text-anchor="middle">수집 시트</text>
    <text class="dg-t-sm" x="110" y="86" text-anchor="middle">배송비 칼럼</text>
    <text class="dg-t-sm" x="110" y="122" text-anchor="middle">step1~2 지원</text>
  </g>
  <g>
    <rect class="dg-box" x="240" y="40" width="180" height="62" rx="8"/>
    <text class="dg-t-hd" x="330" y="66" text-anchor="middle">헤더 감지</text>
    <text class="dg-t-sm" x="330" y="86" text-anchor="middle">배송비 키워드</text>
  </g>
  <g>
    <rect class="dg-box" x="460" y="40" width="180" height="62" rx="8"/>
    <text class="dg-t-hd" x="550" y="66" text-anchor="middle">금액 파싱, 매칭</text>
    <text class="dg-t-sm" x="550" y="86" text-anchor="middle">$1,200 → 1200</text>
  </g>
  <g>
    <rect class="dg-box-ok" x="680" y="40" width="180" height="62" rx="8"/>
    <text class="dg-t-hd" x="770" y="66" text-anchor="middle">배송비 저장</text>
    <text class="dg-t-mono" x="770" y="86" text-anchor="middle">..._shipping_fee</text>
  </g>

  <!-- 화살표: 박스 사이 간격 40 의 중앙 -->
  <path class="dg-line" d="M200,71 H236" marker-end="url(#ar)"/>
  <path class="dg-line" d="M420,71 H456" marker-end="url(#ar)"/>
  <path class="dg-line" d="M640,71 H676" marker-end="url(#ar)"/>
</svg>
```

박스가 5개 이상이면 폭을 140으로 줄이거나 두 줄로 접는다. 6개를 한 줄에 넣으면 글자가 안 들어간다.

---

## 2. 분기와 격리

한 입력이 두 경로로 갈라지고, **한쪽이 실패해도 다른 쪽이 도는** 구조를 보일 때. 격리를 점선 테두리로 표현하면 "서로 영향 없음"이 한눈에 보인다.

```html
<svg viewBox="0 0 880 240" role="img" aria-label="시트 1회 로드 후 상품코드와 결제 정보가 각각 격리 실행">
  <defs>
    <marker id="ar" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7"
            orient="auto-start-reverse"><path d="M0,0 L10,5 L0,10 z" fill="var(--rule-strong)"/></marker>
  </defs>

  <rect class="dg-box-accent" x="20" y="95" width="170" height="56" rx="8"/>
  <text class="dg-t-hd" x="105" y="118" text-anchor="middle">시트 1회 로드</text>
  <text class="dg-t-sm" x="105" y="137" text-anchor="middle">같은 스냅샷 공유</text>

  <!-- 갈라지는 선: 세로로 나눈 뒤 가로 -->
  <path class="dg-line" d="M190,123 H230 V55 H286" marker-end="url(#ar)"/>
  <path class="dg-line" d="M190,123 H230 V191 H286" marker-end="url(#ar)"/>

  <!-- 격리 박스(점선) 안에 실제 처리 -->
  <g>
    <rect class="dg-box-mute" x="290" y="24" width="560" height="62" rx="8"/>
    <text class="dg-t-hd" x="310" y="49">상품코드 동기화</text>
    <text class="dg-t-sm" x="310" y="69">실패해도 아래는 계속 실행, 응답에 실패 사유 기록</text>
  </g>
  <g>
    <rect class="dg-box-mute" x="290" y="160" width="560" height="62" rx="8"/>
    <text class="dg-t-hd" x="310" y="185">결제 정보 동기화</text>
    <text class="dg-t-sm" x="310" y="205">3-way 병합 후 변경분만 append</text>
  </g>

  <text class="dg-t-sm" x="570" y="126" text-anchor="middle">— 서로 격리 —</text>
</svg>
```

---

## 3. 후보 비교 카드

"왜 이 안을 골랐나"는 문서에서 가장 많이 묻는 질문이다. 후보를 나란히 놓고 **탈락 사유를 카드 안에** 적으면 논쟁이 반복되지 않는다.

```html
<svg viewBox="0 0 880 210" role="img" aria-label="저장 위치 후보 3가지 비교와 채택안">
  <!-- 카드 3개: x = 20, 315, 610 (폭 270, 간격 25) -->
  <g>
    <rect class="dg-box-warn" x="20" y="20" width="270" height="170" rx="10"/>
    <text class="dg-t-hd" x="40" y="48">기존 상품 테이블</text>
    <text class="dg-t-sm" x="40" y="72">컬럼 추가</text>
    <line class="dg-line" x1="40" y1="88" x2="270" y2="88"/>
    <text class="dg-t-sm" x="40" y="112">530만 행 리빌드</text>
    <text class="dg-t-sm" x="40" y="132">컬럼 13개, 값 있는 행 0.1%</text>
    <text class="dg-t" x="40" y="166" style="fill:var(--warn)">기각</text>
  </g>

  <g>
    <rect class="dg-box-warn" x="315" y="20" width="270" height="170" rx="10"/>
    <text class="dg-t-hd" x="335" y="48">기존 정산 행</text>
    <text class="dg-t-sm" x="335" y="72">정산 행에 저장</text>
    <line class="dg-line" x1="335" y1="88" x2="565" y2="88"/>
    <text class="dg-t-sm" x="335" y="112">수동 매핑 전제</text>
    <text class="dg-t-sm" x="335" y="132">매핑 없는 주문은 저장 불가</text>
    <text class="dg-t" x="335" y="166" style="fill:var(--warn)">기각</text>
  </g>

  <g>
    <rect class="dg-box-ok" x="610" y="20" width="270" height="170" rx="10"/>
    <text class="dg-t-hd" x="630" y="48">신규 테이블 2개</text>
    <text class="dg-t-sm" x="630" y="72">배송비, 결제 정보 분리</text>
    <line class="dg-line" x1="630" y1="88" x2="860" y2="88"/>
    <text class="dg-t-sm" x="630" y="112">기존 테이블 변경 없음</text>
    <text class="dg-t-sm" x="630" y="132">쓰기 주체, 시점이 달라 분리</text>
    <text class="dg-t" x="630" y="166" style="fill:var(--ok)">채택</text>
  </g>
</svg>
```

---

## 4. 테이블 관계도

이어지는 선에 **조인 키**를 적는다. 그게 없으면 관계도가 아니라 그냥 상자 그림이 된다.

```html
<svg viewBox="0 0 880 260" role="img" aria-label="주문 항목을 축으로 한 테이블 관계">
  <!-- 중심 -->
  <rect class="dg-box-accent" x="330" y="105" width="220" height="52" rx="8"/>
  <text class="dg-t-hd" x="440" y="128" text-anchor="middle">order_item</text>
  <text class="dg-t-sm" x="440" y="147" text-anchor="middle">주문 × 상품</text>

  <!-- 위성 -->
  <rect class="dg-box-ok" x="30" y="20" width="230" height="52" rx="8"/>
  <text class="dg-t-mono" x="145" y="43" text-anchor="middle">..._shipping_fee</text>
  <text class="dg-t-sm" x="145" y="61" text-anchor="middle">배송비, 가변 1행</text>

  <rect class="dg-box-ok" x="30" y="190" width="230" height="52" rx="8"/>
  <text class="dg-t-mono" x="145" y="213" text-anchor="middle">..._payment</text>
  <text class="dg-t-sm" x="145" y="231" text-anchor="middle">결제 정보, append-only</text>

  <rect class="dg-box-mute" x="620" y="105" width="230" height="52" rx="8"/>
  <text class="dg-t-mono" x="735" y="128" text-anchor="middle">..._item_settlement</text>
  <text class="dg-t-sm" x="735" y="146" text-anchor="middle">정산, 3단계 범위</text>

  <!-- 연결선 + 키 라벨 -->
  <path class="dg-line-accent" d="M330,120 H290 V46 H264"/>
  <text class="dg-t-sm" x="297" y="86">order_item_id</text>

  <path class="dg-line-accent" d="M330,142 H290 V216 H264"/>
  <text class="dg-t-sm" x="297" y="180">order_item_id</text>

  <path class="dg-line" d="M550,131 H616" stroke-dasharray="5 3"/>
  <text class="dg-t-sm" x="583" y="122" text-anchor="middle">3단계</text>
</svg>
```

---

## 5. 알고리즘 판정

가장 중요한 레시피. 규칙을 문장으로 설명하면 잘 안 읽히므로 **실제 값이 흐르는 예시**로 보여준다. 입력 상태 → 판정 → 결과.

```html
<svg viewBox="0 0 880 300" role="img" aria-label="3-way 병합 예시: 수기 정정이 유지되고 시트가 바꾼 필드만 반영">
  <!-- 입력 3개 -->
  <g>
    <rect class="dg-box" x="20" y="30" width="250" height="96" rx="8"/>
    <text class="dg-t-hd" x="36" y="54">base, 지난 시트</text>
    <text class="dg-t-mono" x="36" y="79">email  = wrong@x.com</text>
    <text class="dg-t-mono" x="36" y="102">type   = CHECKING</text>
  </g>
  <g>
    <rect class="dg-box-accent" x="20" y="140" width="250" height="96" rx="8"/>
    <text class="dg-t-hd" x="36" y="164">current, 현재값</text>
    <text class="dg-t-mono" x="36" y="189" style="fill:var(--accent)">email  = correct@x.com</text>
    <text class="dg-t-sm" x="36" y="207">← CR 수기 정정</text>
    <text class="dg-t-mono" x="36" y="228">type   = CHECKING</text>
  </g>
  <g>
    <rect class="dg-box" x="20" y="250" width="250" height="40" rx="8"/>
    <text class="dg-t-hd" x="36" y="266">sheet, 이번 시트</text>
    <text class="dg-t-mono" x="36" y="284">email=wrong, type=SAVINGS</text>
  </g>

  <!-- 판정 -->
  <rect class="dg-box-mute" x="320" y="80" width="220" height="150" rx="10"/>
  <text class="dg-t-hd" x="430" y="108" text-anchor="middle">필드별 판정</text>
  <text class="dg-t-sm" x="340" y="136">sheet ≠ base 인 필드만</text>
  <text class="dg-t-sm" x="340" y="156">시트 값 채택</text>
  <text class="dg-t-sm" x="340" y="184">나머지는 current 계승</text>
  <text class="dg-t-sm" x="340" y="210">→ 수기 정정이 살아남는다</text>

  <path class="dg-line" d="M270,78 H316" marker-end="url(#ar)"/>
  <path class="dg-line" d="M270,188 H316" marker-end="url(#ar)"/>
  <path class="dg-line" d="M270,270 H300 V155 H316" marker-end="url(#ar)"/>

  <!-- 결과 -->
  <rect class="dg-box-ok" x="590" y="100" width="270" height="110" rx="8"/>
  <text class="dg-t-hd" x="610" y="126">신규 행</text>
  <text class="dg-t-mono" x="610" y="152" style="fill:var(--ok)">email = correct@x.com</text>
  <text class="dg-t-sm" x="610" y="170">시트가 안 바꿨으므로 유지</text>
  <text class="dg-t-mono" x="610" y="194" style="fill:var(--ok)">type  = SAVINGS</text>

  <path class="dg-line-accent" d="M540,155 H586" marker-end="url(#ar-accent)"/>
</svg>
```

이 형태는 병합, 우선순위, 충돌 해소, 상태 전이 어디에나 쓸 수 있다.

---

## 6. 전후 비교

바뀐 부분만 색으로 강조하고 나머지는 흐리게. 전체를 두 번 그리되 차이가 눈에 띄게.

```html
<svg viewBox="0 0 880 150" role="img" aria-label="상세 조회가 주문 전체 로드에서 단건 조회로 변경">
  <text class="dg-t-hd" x="20" y="28">이전</text>
  <rect class="dg-box-warn" x="20" y="42" width="390" height="80" rx="8"/>
  <text class="dg-t-mono" x="38" y="70">findShippingFeesByOrderId()</text>
  <text class="dg-t-sm" x="38" y="94">주문 전체 로드 → 자바에서 1건 필터</text>
  <text class="dg-t-sm" x="38" y="112" style="fill:var(--warn)">주문 항목 수에 비례해 비용 증가</text>

  <text class="dg-t-hd" x="470" y="28">이후</text>
  <rect class="dg-box-ok" x="470" y="42" width="390" height="80" rx="8"/>
  <text class="dg-t-mono" x="488" y="70">findShippingFeeBy...Id()</text>
  <text class="dg-t-sm" x="488" y="94">유니크 키 단건 조회</text>
  <text class="dg-t-sm" x="488" y="112" style="fill:var(--ok)">주문 크기와 무관</text>

  <path class="dg-line-accent" d="M414,82 H466" marker-end="url(#ar-accent)"/>
</svg>
```

---

## 7. 폴백 체인

순서대로 시도하다 실패하면 다음으로 넘어가는 구조. 마지막에 **전부 실패했을 때 어떻게 되는지**를 반드시 그린다.

```html
<svg viewBox="0 0 880 130" role="img" aria-label="핸들, 핸들변경 이력, 이메일 순으로 매칭 시도">
  <g>
    <rect class="dg-box" x="20" y="30" width="190" height="56" rx="8"/>
    <text class="dg-t-hd" x="115" y="54" text-anchor="middle">1, 핸들</text>
    <text class="dg-t-sm" x="115" y="74" text-anchor="middle">소문자 정규화</text>
  </g>
  <g>
    <rect class="dg-box" x="240" y="30" width="190" height="56" rx="8"/>
    <text class="dg-t-hd" x="335" y="54" text-anchor="middle">2, 핸들 변경 이력</text>
    <text class="dg-t-sm" x="335" y="74" text-anchor="middle">id_history 직접 조회</text>
  </g>
  <g>
    <rect class="dg-box" x="460" y="30" width="190" height="56" rx="8"/>
    <text class="dg-t-hd" x="555" y="54" text-anchor="middle">3, 이메일</text>
    <text class="dg-t-sm" x="555" y="74" text-anchor="middle">유일 매칭일 때만</text>
  </g>
  <g>
    <rect class="dg-box-warn" x="680" y="30" width="180" height="56" rx="8"/>
    <text class="dg-t-hd" x="770" y="54" text-anchor="middle">미매칭</text>
    <text class="dg-t-sm" x="770" y="74" text-anchor="middle">응답에 노출, 버리지 않음</text>
  </g>

  <path class="dg-line" d="M210,58 H236" marker-end="url(#ar)"/>
  <path class="dg-line" d="M430,58 H456" marker-end="url(#ar)"/>
  <path class="dg-line" d="M650,58 H676" marker-end="url(#ar)"/>
  <text class="dg-t-sm" x="223" y="105" text-anchor="middle">실패</text>
  <text class="dg-t-sm" x="443" y="105" text-anchor="middle">실패</text>
  <text class="dg-t-sm" x="663" y="105" text-anchor="middle">실패</text>
</svg>
```

---

## 8. 좌표 계산 요령

매번 헷갈리는 것들.

**가로 균등 배치** — 폭 880, 좌우 여백 20씩이면 쓸 수 있는 폭은 840. 박스 n개, 간격 g일 때 박스 폭은 `(840 - g*(n-1)) / n`.

| 박스 수 | 간격 | 박스 폭 | x 좌표 |
|---|---|---|---|
| 3 | 25 | 263 | 20, 308, 596 |
| 3 | 40 | 253 | 20, 313, 606 |
| 4 | 40 | 180 | 20, 240, 460, 680 |
| 5 | 30 | 144 | 20, 194, 368, 542, 716 |

**텍스트 세로 위치** — `<rect y>` 기준으로 첫 줄은 `y + 26`, 다음 줄부터 `+20~24`씩. 박스 높이가 56이면 두 줄, 96이면 세 줄이 적당하다.

**가운데 정렬** — `text-anchor="middle"` 을 쓰고 x 는 박스 중심(`x + width/2`). 왼쪽 정렬이면 `x + 16~20`.

**꺾인 화살표** — `d="M시작x,시작y H중간x V목표y H목표x"`. 직각으로 꺾이는 게 대각선보다 읽기 쉽다.

**높이 정하기** — 마지막 요소의 아래 좌표 + 20. 남는 여백이 크면 도형이 붕 뜬다.

**글자가 넘칠 때** — 줄여 쓰거나 `<tspan x="같은x" dy="18">` 으로 다음 줄. 폰트 크기를 11 이하로 낮추지 말 것.
