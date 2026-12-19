# SVG diagram recipes

A set of skeletons you can paste and only change the values. Calculating coordinates from scratch every time is slow and breaks alignment, so pick from here first.

Common premise: the `.dg-*` classes and `<marker id="ar">` of `template.html` are already defined. Use a `viewBox` width of **880** by default (it fits the body width). Adjust the height to the content.

## Contents

1. [Horizontal pipeline](#1-horizontal-pipeline): time order, steps
2. [Branching and isolation](#2-branching-and-isolation): one input into two branches
3. [Candidate comparison cards](#3-candidate-comparison-cards): why this option was chosen
4. [Table relation diagram](#4-table-relation-diagram): data structure
5. [Algorithm decision](#5-algorithm-decision): input → rule → result, with real values
6. [Before and after](#6-before-and-after): emphasize only what changed
7. [Fallback chain](#7-fallback-chain): try in sequence
8. [How to calculate coordinates](#8-how-to-calculate-coordinates)

---

## 1. Horizontal pipeline

For steps that follow each other in time. A label under each box saying **when it runs** makes it faster to understand.

```html
<svg viewBox="0 0 880 170" role="img" aria-label="Four steps from the intake sheet to the stored shipping fee">
  <defs>
    <marker id="ar" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7"
            orient="auto-start-reverse"><path d="M0,0 L10,5 L0,10 z" fill="var(--rule-strong)"/></marker>
  </defs>

  <!-- 4 boxes: x = 20, 240, 460, 680 (width 180, gap 40) -->
  <g>
    <rect class="dg-box-accent" x="20"  y="40" width="180" height="62" rx="8"/>
    <text class="dg-t-hd" x="110" y="66" text-anchor="middle">Intake sheet</text>
    <text class="dg-t-sm" x="110" y="86" text-anchor="middle">shipping fee column</text>
    <text class="dg-t-sm" x="110" y="122" text-anchor="middle">supports step1~2</text>
  </g>
  <g>
    <rect class="dg-box" x="240" y="40" width="180" height="62" rx="8"/>
    <text class="dg-t-hd" x="330" y="66" text-anchor="middle">Detect header</text>
    <text class="dg-t-sm" x="330" y="86" text-anchor="middle">shipping fee keyword</text>
  </g>
  <g>
    <rect class="dg-box" x="460" y="40" width="180" height="62" rx="8"/>
    <text class="dg-t-hd" x="550" y="66" text-anchor="middle">Parse, match amount</text>
    <text class="dg-t-sm" x="550" y="86" text-anchor="middle">$1,200 → 1200</text>
  </g>
  <g>
    <rect class="dg-box-ok" x="680" y="40" width="180" height="62" rx="8"/>
    <text class="dg-t-hd" x="770" y="66" text-anchor="middle">Save shipping fee</text>
    <text class="dg-t-mono" x="770" y="86" text-anchor="middle">..._shipping_fee</text>
  </g>

  <!-- arrows: centered in the gap of 40 between boxes -->
  <path class="dg-line" d="M200,71 H236" marker-end="url(#ar)"/>
  <path class="dg-line" d="M420,71 H456" marker-end="url(#ar)"/>
  <path class="dg-line" d="M640,71 H676" marker-end="url(#ar)"/>
</svg>
```

With 5 or more boxes, reduce the width to 140 or fold into two rows. With 6 in one row the text does not fit.

---

## 2. Branching and isolation

For showing a structure where one input splits into two paths and **one side keeps running even if the other fails**. Showing the isolation with a dashed border makes "they do not affect each other" visible at a glance.

```html
<svg viewBox="0 0 880 240" role="img" aria-label="After one sheet load, product codes and payment info each run in isolation">
  <defs>
    <marker id="ar" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7"
            orient="auto-start-reverse"><path d="M0,0 L10,5 L0,10 z" fill="var(--rule-strong)"/></marker>
  </defs>

  <rect class="dg-box-accent" x="20" y="95" width="170" height="56" rx="8"/>
  <text class="dg-t-hd" x="105" y="118" text-anchor="middle">Load sheet once</text>
  <text class="dg-t-sm" x="105" y="137" text-anchor="middle">share one snapshot</text>

  <!-- splitting lines: split vertically, then go horizontal -->
  <path class="dg-line" d="M190,123 H230 V55 H286" marker-end="url(#ar)"/>
  <path class="dg-line" d="M190,123 H230 V191 H286" marker-end="url(#ar)"/>

  <!-- actual processing inside the isolation boxes (dashed) -->
  <g>
    <rect class="dg-box-mute" x="290" y="24" width="560" height="62" rx="8"/>
    <text class="dg-t-hd" x="310" y="49">Product code sync</text>
    <text class="dg-t-sm" x="310" y="69">If it fails, the one below still runs. The failure reason goes into the response</text>
  </g>
  <g>
    <rect class="dg-box-mute" x="290" y="160" width="560" height="62" rx="8"/>
    <text class="dg-t-hd" x="310" y="185">Payment info sync</text>
    <text class="dg-t-sm" x="310" y="205">3-way merge, then append only the changes</text>
  </g>

  <text class="dg-t-sm" x="570" y="126" text-anchor="middle">isolated from each other</text>
</svg>
```

---

## 3. Candidate comparison cards

"Why was this option chosen" is the question asked most often about a document. Put the candidates side by side and write **the rejection reason inside the card**, and the argument does not repeat.

```html
<svg viewBox="0 0 880 210" role="img" aria-label="Comparison of 3 storage candidates and the chosen one">
  <!-- 3 cards: x = 20, 315, 610 (width 270, gap 25) -->
  <g>
    <rect class="dg-box-warn" x="20" y="20" width="270" height="170" rx="10"/>
    <text class="dg-t-hd" x="40" y="48">Existing product table</text>
    <text class="dg-t-sm" x="40" y="72">add columns</text>
    <line class="dg-line" x1="40" y1="88" x2="270" y2="88"/>
    <text class="dg-t-sm" x="40" y="112">rebuild of 5.3M rows</text>
    <text class="dg-t-sm" x="40" y="132">13 columns, 0.1% of rows have values</text>
    <text class="dg-t" x="40" y="166" style="fill:var(--warn)">Rejected</text>
  </g>

  <g>
    <rect class="dg-box-warn" x="315" y="20" width="270" height="170" rx="10"/>
    <text class="dg-t-hd" x="335" y="48">Existing settlement row</text>
    <text class="dg-t-sm" x="335" y="72">store in the settlement row</text>
    <line class="dg-line" x1="335" y1="88" x2="565" y2="88"/>
    <text class="dg-t-sm" x="335" y="112">requires manual mapping</text>
    <text class="dg-t-sm" x="335" y="132">unmapped orders cannot be stored</text>
    <text class="dg-t" x="335" y="166" style="fill:var(--warn)">Rejected</text>
  </g>

  <g>
    <rect class="dg-box-ok" x="610" y="20" width="270" height="170" rx="10"/>
    <text class="dg-t-hd" x="630" y="48">2 new tables</text>
    <text class="dg-t-sm" x="630" y="72">shipping fee, payment info split</text>
    <line class="dg-line" x1="630" y1="88" x2="860" y2="88"/>
    <text class="dg-t-sm" x="630" y="112">no change to existing tables</text>
    <text class="dg-t-sm" x="630" y="132">split: different writer and timing</text>
    <text class="dg-t" x="630" y="166" style="fill:var(--ok)">Chosen</text>
  </g>
</svg>
```

---

## 4. Table relation diagram

Write the **join key** on the connecting line. Without it, it is not a relation diagram but just a picture of boxes.

```html
<svg viewBox="0 0 880 260" role="img" aria-label="Table relations centered on the order item">
  <!-- center -->
  <rect class="dg-box-accent" x="330" y="105" width="220" height="52" rx="8"/>
  <text class="dg-t-hd" x="440" y="128" text-anchor="middle">order_item</text>
  <text class="dg-t-sm" x="440" y="147" text-anchor="middle">order × product</text>

  <!-- satellites -->
  <rect class="dg-box-ok" x="30" y="20" width="230" height="52" rx="8"/>
  <text class="dg-t-mono" x="145" y="43" text-anchor="middle">..._shipping_fee</text>
  <text class="dg-t-sm" x="145" y="61" text-anchor="middle">shipping fee, 1 mutable row</text>

  <rect class="dg-box-ok" x="30" y="190" width="230" height="52" rx="8"/>
  <text class="dg-t-mono" x="145" y="213" text-anchor="middle">..._payment</text>
  <text class="dg-t-sm" x="145" y="231" text-anchor="middle">payment info, append-only</text>

  <rect class="dg-box-mute" x="620" y="105" width="230" height="52" rx="8"/>
  <text class="dg-t-mono" x="735" y="128" text-anchor="middle">..._item_settlement</text>
  <text class="dg-t-sm" x="735" y="146" text-anchor="middle">settlement, phase 3 scope</text>

  <!-- connecting lines + key labels -->
  <path class="dg-line-accent" d="M330,120 H290 V46 H264"/>
  <text class="dg-t-sm" x="297" y="86">order_item_id</text>

  <path class="dg-line-accent" d="M330,142 H290 V216 H264"/>
  <text class="dg-t-sm" x="297" y="180">order_item_id</text>

  <path class="dg-line" d="M550,131 H616" stroke-dasharray="5 3"/>
  <text class="dg-t-sm" x="583" y="122" text-anchor="middle">phase 3</text>
</svg>
```

---

## 5. Algorithm decision

The most important recipe. Rules explained in sentences are hard to read, so show them as **an example with real values flowing through**. Input state → decision → result.

```html
<svg viewBox="0 0 880 300" role="img" aria-label="3-way merge example: the manual correction stays and only fields the sheet changed are applied">
  <!-- 3 inputs -->
  <g>
    <rect class="dg-box" x="20" y="30" width="250" height="96" rx="8"/>
    <text class="dg-t-hd" x="36" y="54">base, last sheet</text>
    <text class="dg-t-mono" x="36" y="79">email  = wrong@x.com</text>
    <text class="dg-t-mono" x="36" y="102">type   = CHECKING</text>
  </g>
  <g>
    <rect class="dg-box-accent" x="20" y="140" width="250" height="96" rx="8"/>
    <text class="dg-t-hd" x="36" y="164">current, current value</text>
    <text class="dg-t-mono" x="36" y="189" style="fill:var(--accent)">email  = correct@x.com</text>
    <text class="dg-t-sm" x="36" y="207">← manual correction by CR</text>
    <text class="dg-t-mono" x="36" y="228">type   = CHECKING</text>
  </g>
  <g>
    <rect class="dg-box" x="20" y="250" width="250" height="40" rx="8"/>
    <text class="dg-t-hd" x="36" y="266">sheet, this sheet</text>
    <text class="dg-t-mono" x="36" y="284">email=wrong, type=SAVINGS</text>
  </g>

  <!-- decision -->
  <rect class="dg-box-mute" x="320" y="80" width="220" height="150" rx="10"/>
  <text class="dg-t-hd" x="430" y="108" text-anchor="middle">Decision per field</text>
  <text class="dg-t-sm" x="340" y="136">only fields where sheet ≠ base</text>
  <text class="dg-t-sm" x="340" y="156">take the sheet value</text>
  <text class="dg-t-sm" x="340" y="184">the rest keep current</text>
  <text class="dg-t-sm" x="340" y="210">→ manual correction survives</text>

  <path class="dg-line" d="M270,78 H316" marker-end="url(#ar)"/>
  <path class="dg-line" d="M270,188 H316" marker-end="url(#ar)"/>
  <path class="dg-line" d="M270,270 H300 V155 H316" marker-end="url(#ar)"/>

  <!-- result -->
  <rect class="dg-box-ok" x="590" y="100" width="270" height="110" rx="8"/>
  <text class="dg-t-hd" x="610" y="126">New row</text>
  <text class="dg-t-mono" x="610" y="152" style="fill:var(--ok)">email = correct@x.com</text>
  <text class="dg-t-sm" x="610" y="170">kept, the sheet did not change it</text>
  <text class="dg-t-mono" x="610" y="194" style="fill:var(--ok)">type  = SAVINGS</text>

  <path class="dg-line-accent" d="M540,155 H586" marker-end="url(#ar-accent)"/>
</svg>
```

This form works anywhere: merging, priority, conflict resolution, state transitions.

---

## 6. Before and after

Emphasize only the changed part with color and keep the rest faint. Draw the whole thing twice, but make the difference stand out.

```html
<svg viewBox="0 0 880 150" role="img" aria-label="Detail query changed from loading the whole order to a single-row lookup">
  <text class="dg-t-hd" x="20" y="28">Before</text>
  <rect class="dg-box-warn" x="20" y="42" width="390" height="80" rx="8"/>
  <text class="dg-t-mono" x="38" y="70">findShippingFeesByOrderId()</text>
  <text class="dg-t-sm" x="38" y="94">load whole order → filter 1 row in Java</text>
  <text class="dg-t-sm" x="38" y="112" style="fill:var(--warn)">cost grows with the number of order items</text>

  <text class="dg-t-hd" x="470" y="28">After</text>
  <rect class="dg-box-ok" x="470" y="42" width="390" height="80" rx="8"/>
  <text class="dg-t-mono" x="488" y="70">findShippingFeeBy...Id()</text>
  <text class="dg-t-sm" x="488" y="94">single-row lookup by unique key</text>
  <text class="dg-t-sm" x="488" y="112" style="fill:var(--ok)">independent of order size</text>

  <path class="dg-line-accent" d="M414,82 H466" marker-end="url(#ar-accent)"/>
</svg>
```

---

## 7. Fallback chain

A structure that tries in order and moves to the next on failure. Always draw **what happens when everything failed** at the end.

```html
<svg viewBox="0 0 880 130" role="img" aria-label="Tries to match by handle, handle change history, then email">
  <g>
    <rect class="dg-box" x="20" y="30" width="190" height="56" rx="8"/>
    <text class="dg-t-hd" x="115" y="54" text-anchor="middle">1, Handle</text>
    <text class="dg-t-sm" x="115" y="74" text-anchor="middle">lowercase normalization</text>
  </g>
  <g>
    <rect class="dg-box" x="240" y="30" width="190" height="56" rx="8"/>
    <text class="dg-t-hd" x="335" y="54" text-anchor="middle">2, Handle history</text>
    <text class="dg-t-sm" x="335" y="74" text-anchor="middle">direct id_history lookup</text>
  </g>
  <g>
    <rect class="dg-box" x="460" y="30" width="190" height="56" rx="8"/>
    <text class="dg-t-hd" x="555" y="54" text-anchor="middle">3, Email</text>
    <text class="dg-t-sm" x="555" y="74" text-anchor="middle">only if the match is unique</text>
  </g>
  <g>
    <rect class="dg-box-warn" x="680" y="30" width="180" height="56" rx="8"/>
    <text class="dg-t-hd" x="770" y="54" text-anchor="middle">Unmatched</text>
    <text class="dg-t-sm" x="770" y="74" text-anchor="middle">in response, not dropped</text>
  </g>

  <path class="dg-line" d="M210,58 H236" marker-end="url(#ar)"/>
  <path class="dg-line" d="M430,58 H456" marker-end="url(#ar)"/>
  <path class="dg-line" d="M650,58 H676" marker-end="url(#ar)"/>
  <text class="dg-t-sm" x="223" y="105" text-anchor="middle">fail</text>
  <text class="dg-t-sm" x="443" y="105" text-anchor="middle">fail</text>
  <text class="dg-t-sm" x="663" y="105" text-anchor="middle">fail</text>
</svg>
```

---

## 8. How to calculate coordinates

Things that are confusing every time.

**Even horizontal spacing**: with a width of 880 and left and right margins of 20 each, the usable width is 840. With n boxes and gap g, the box width is `(840 - g*(n-1)) / n`.

| Boxes | Gap | Box width | x coordinates |
|---|---|---|---|
| 3 | 25 | 263 | 20, 308, 596 |
| 3 | 40 | 253 | 20, 313, 606 |
| 4 | 40 | 180 | 20, 240, 460, 680 |
| 5 | 30 | 144 | 20, 194, 368, 542, 716 |

**Vertical text position**: relative to `<rect y>`, the first line is at `y + 26`, and each next line adds `+20~24`. A box height of 56 suits two lines, 96 suits three.

**Center alignment**: use `text-anchor="middle"` and set x to the center of the box (`x + width/2`). For left alignment use `x + 16~20`.

**Bent arrows**: `d="M startX,startY H midX V targetY H targetX"`. Right-angle bends are easier to read than diagonals.

**Choosing the height**: bottom coordinate of the last element + 20. If too much space is left, the diagram looks like it is floating.

**When text overflows**: shorten it, or move to the next line with `<tspan x="sameX" dy="18">`. Do not lower the font size to 11 or below.
