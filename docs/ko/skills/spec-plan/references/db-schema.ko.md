> 한국어판: 원본은 [skills/spec-plan/references/db-schema.md](../../../../../skills/spec-plan/references/db-schema.md)이고, 설치되는 것도 원본이다. 이 파일은 읽기용이다.

# DB 스키마와 실행 계획 조회

스펙을 쓰기 전에 실제 컬럼과 인덱스를 확인하는 절차다. 인덱스 이름을 추측으로 쓰지 않기 위해서다.

## 규칙

이 절차는 QA나 로컬 DB에 읽기 전용으로 접속할 수 있을 때만 쓴다. 접속할 수 없으면 조회를 건너뛰고 "리스크와 주의"에 "스키마 미확인"으로 적는다.

- **운영 DB는 보지 않는다.** 스키마 조회라도 QA나 로컬만 쓴다. `hooks/block-dangerous-sql.sh`가 함께 막는다
- **쓰지 않는다.** DML(`INSERT`, `UPDATE`, `DELETE`)도 DDL도 실행하지 않는다. 테이블 변경은 `WORK-SPEC-{기능명}.sql`에 DDL로 적을 뿐이다. `EXPLAIN ANALYZE`도 쿼리를 실제로 실행하므로 쓰지 않는다
- **테이블 데이터는 읽지 않는다.** 스키마(`SHOW`, `DESCRIBE`, `INFORMATION_SCHEMA`)와 실행 계획(`EXPLAIN`)만 본다. QA 데이터에는 운영에서 복사한 개인정보가 섞일 수 있고, 에이전트가 읽은 값은 모델로 넘어간다. 훅이 테이블 데이터 `SELECT`와 데이터 덤프를 막는다
- 훅은 QA DML을 기본으로 막고, 테스트 데이터를 넣어야 하는 사용자만 환경변수로 명시해 연다(설정은 훅 머리 주석). 이 스킬들은 그 설정이 필요 없다. 열려 있어도 위 규칙대로 쓰지 않는다
- 데이터 값이 꼭 필요하면 사용자에게 요청한다. 사용자가 필요한 만큼만(개수, 분포, 가린 예시) 조회해 전달한다
- 접속 정보를 스펙, 커밋, 이 문서에 적지 않는다

## 접속

접속 정보는 프로젝트 설정(`application-*.yml`의 `spring.datasource.*`)이나 사용자에게서 받는다. 비밀번호는 명령줄 인자 대신 MySQL 로그인 경로로 넘긴다.

```bash
mysql_config_editor set --login-path=qa-orders --host={QA 호스트} --user={계정} --password   # 한 번만, 사용자가 직접
mysql --login-path=qa-orders -D {스키마} -e "SHOW INDEX FROM orders;"
```

`-p{비밀번호}` 형태는 셸 기록과 프로세스 목록에 남으므로 쓰지 않는다. 로그인 경로를 만들 수 없으면 사용자에게 조회를 요청한다.

운영 차단 훅은 접속 대상(호스트, 로그인 경로 이름)을 보고 판단한다. 로그인 경로 이름에 환경을 드러낸다(`qa-orders`, `prod-orders`). `db1`처럼 이름만으로 운영인지 알 수 없으면 훅이 운영 접속을 막지 못한다.

접속이 안 되면 조회를 건너뛰고 "리스크와 주의"에 "스키마 미확인"으로 적는다.

## 쓰는 조회

```sql
SHOW CREATE TABLE {table};

SHOW INDEX FROM {table};

SELECT COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE, COLUMN_DEFAULT, COLUMN_COMMENT
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_SCHEMA = '{schema}' AND TABLE_NAME = '{table}'
ORDER BY ORDINAL_POSITION;

SELECT TABLE_NAME, TABLE_ROWS
FROM INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA = '{schema}' AND TABLE_NAME IN ('{table1}', '{table2}');
```

`TABLE_ROWS`는 추정치다. 수십 행짜리 코드 테이블인지, 큰 테이블인지 가르는 데만 쓴다.

## 쿼리 문장 점검 (EXPLAIN 전)

실행 계획을 보기 전에 SQL 문장만 읽고 거른다. 계획 표는 "인덱스를 안 탔다"는 결과만 보여 주고 이유는 문장에 있는 경우가 많다. 동적 SQL은 EXPLAIN에 쓸 분기를 펼친 문장으로 본다. 문장 점검과 계획이 엇갈리면 계획을 믿는다.

| 문장에 보이는 것 | 왜 문제인가 | 고치는 방향 |
|---|---|---|
| 필터 컬럼을 함수로 감쌈 (`DATE(created_at) = ?`, `UPPER(code) = ?`) | 컬럼 값을 바꾼 뒤 비교하므로 그 컬럼의 인덱스를 못 쓴다 | 범위 조건으로 바꾼다 (`created_at >= ? AND created_at < ?`) |
| 앞에 와일드카드가 붙은 `LIKE '%어'` | B-tree 인덱스는 앞부분이 정해져야 탈 수 있다 | 앞 고정 검색으로 바꿀 수 있는지 묻거나, 전문 검색을 "미확정 결정"으로 보낸다 |
| `ORDER BY`만 있고 `LIMIT`이 없음 | 조건에 맞는 전체를 정렬한다. 큰 테이블이면 filesort가 커진다 | 화면이나 배치가 실제로 쓰는 건수만큼 `LIMIT`, 또는 정렬 컬럼을 인덱스 뒤쪽에 맞춘다 |
| 큰 `OFFSET` (`LIMIT 20 OFFSET 100000`) | 버릴 행까지 모두 읽는다. 뒤 페이지일수록 느려진다 | 마지막 키 기준 조회(`WHERE id < ? ORDER BY id DESC LIMIT 20`) |
| `NOT IN (서브쿼리)` | 서브쿼리 결과에 NULL이 하나라도 있으면 결과가 비어 버린다 | `NOT EXISTS`나 `LEFT JOIN ... IS NULL` |
| 문자 컬럼을 숫자와 비교 (`VARCHAR` 컬럼에 숫자 바인딩, `order_no = 12345`) | 행마다 컬럼 값이 숫자로 변환되어 그 컬럼의 인덱스를 못 쓴다. `possible_keys`에는 있는데 `key`가 NULL로 나오거나 `type`이 `index`, `ALL`이 된다. 반대로 숫자 컬럼에 문자를 바인딩하면 상수 쪽이 변환되어 보통 인덱스를 탄다 | 바인딩 타입을 컬럼 타입에 맞춘다. MyBatis는 파라미터의 자바 타입과 `jdbcType`을 확인 |
| 조인 컬럼의 문자셋이나 콜레이션이 다름 | 한쪽 컬럼이 변환되어 조인 대상 쪽 인덱스를 못 쓴다 | 두 테이블의 `SHOW CREATE TABLE`로 컬럼 정의를 대조한다. 맞추는 DDL은 "미확정 결정"으로 |
| MyBatis `${...}` 치환 | 값이 SQL 문장에 그대로 붙어 주입 위험이 있고, 값마다 다른 문장이 된다 | `#{...}`로 바꾼다. 정렬 컬럼처럼 `${}`가 꼭 필요하면 호출부에서 값 출처를 확인하고 허용 목록으로 막는다 |

걸린 항목은 고치거나, 그대로 두는 이유를 SQL 코드블록 아래에 한 줄로 적는다.

## 실행 계획 (EXPLAIN)

설계 단계(`/spec-plan`)와 구현 뒤(`/spec-build`) 모두 이 기준을 쓴다.

```sql
EXPLAIN SELECT ...;                 -- 조회
EXPLAIN UPDATE ... WHERE ...;       -- UPDATE, DELETE도 앞에 EXPLAIN을 붙이면 실행하지 않고 계획만 본다
EXPLAIN FORMAT=TREE SELECT ...;     -- 조인 순서를 볼 때
```

- 바인딩 값은 데이터를 조회하지 않고 정한다. 코드의 enum과 상수, 테스트 픽스처, 화면 기본값에서 가져온다. 분포가 치우친 컬럼(상태값 등)은 값마다 따로 보고, 분포가 결과를 가를 것 같으면 `SHOW INDEX`의 `Cardinality`를 참고하거나 사용자에게 건수를 요청한다
- MyBatis 동적 SQL은 가장 자주 쓰일 분기 하나를 실제 SQL로 펼쳐서 본다. 어느 분기를 봤는지 적는다

`EXPLAIN ANALYZE`는 쿼리를 실제로 실행하므로 쓰지 않는다. 훅이 막는다.

불합격 기준:

| 보는 것 | 불합격 |
|---|---|
| `type` | `ALL`, `index` (수십 행짜리 코드 테이블은 제외) |
| `key` | NULL |
| `Extra` | 큰 테이블에서 `Using filesort`, `Using temporary` |
| `rows` | 결과 건수에 비해 지나치게 큼. 기준은 "이 화면이나 배치가 실제로 몇 건을 다루나"와 비교한다 |

`rows`는 통계 기반 추정치다. 다른 기준을 통과했는데 `rows`만 이상하면 `ANALYZE TABLE`을 돌리지 말고(통계를 바꾸는 명령이고 훅도 막는다) 사용자에게 알린다.

### 판독 표 (MySQL)

불합격 기준만으로 원인이 안 보일 때 열별로 이렇게 읽는다.

| 열 | 읽는 법 | 이상할 때 의심할 것 |
|---|---|---|
| `type` | 좋은 순서로 `const`, `eq_ref`, `ref`, `range`, `index`, `ALL`. `index`는 인덱스 전체를 훑는 것이라 `ALL`과 비슷하게 본다 | 구동 조건의 선두 컬럼이 인덱스 첫 컬럼과 다름 |
| `possible_keys`와 `key` | 후보가 있는데 `key`가 NULL이면 옵티마이저가 버린 것이다 | 문자 컬럼을 숫자와 비교, 함수로 감싼 컬럼, 선택도가 낮은 값(상태값 하나가 대부분) |
| `key_len` | 복합 인덱스에서 앞에서부터 몇 개 컬럼을 썼는지 바이트로 알려 준다. 아래 계산으로 컬럼 수를 거꾸로 센다 | 기대보다 짧으면 중간 컬럼이 범위 조건이거나 조건에서 빠졌다 |
| `rows`와 `filtered` | `rows`는 읽을 것으로 추정한 행 수, `rows` × `filtered`%는 조건을 거쳐 다음 테이블과 조인될 추정 건수다. 둘 다 통계 기반 추정치이고 실제 건수는 데이터를 읽어야 알 수 있으므로 사용자에게 요청한다 | `rows`가 크고 `filtered`가 낮으면 인덱스가 필터 조건 일부만 덮는다 |
| `Extra` | `Using index`는 테이블을 안 읽는 커버링이라 좋다. `Using index condition`은 인덱스 단계에서 일부 걸러 냈다는 뜻이다 | `Using filesort`, `Using temporary`, `Using join buffer`(조인 컬럼에 인덱스가 없음) |

`key_len` 계산: 컬럼마다 바이트를 더한다. `INT` 4, `BIGINT` 8, `DATE` 3, `DATETIME` 5, `VARCHAR(n)`은 n × 문자당 최대 바이트(utf8mb4는 4) + 2. NULL 허용 컬럼은 1을 더한다. 예를 들어 `idx(store_id BIGINT NOT NULL, status VARCHAR(20) utf8mb4 NOT NULL)`에서 `key_len=8`이면 `store_id`만, `90`이면 두 컬럼을 다 쓴 것이다. 컬럼 정의는 `SHOW CREATE TABLE`에서 확인한다.

### 고칠 때

- 한 번에 하나만 바꾼다(문장, 조인 순서, 인덱스 중 하나). 여러 개를 한꺼번에 바꾸면 무엇이 효과였는지 알 수 없다
- 바꾸기 전 EXPLAIN을 기준선으로 남기고, 바꾼 뒤 같은 바인딩 값으로 다시 본다. `.sql` 파일에 `전 → 후`로 적는다
- 여기서 측정은 EXPLAIN 비교까지다. 실제 실행 시간은 쿼리를 돌려 데이터를 읽어야 하므로 에이전트가 재지 않고 필요하면 사용자에게 요청한다

## 인덱스를 새로 제안할 때

- `SHOW INDEX`로 기존 인덱스를 `Seq_in_index` 순서로 펼친다. 제안하려는 인덱스의 컬럼이 기존 복합 인덱스의 왼쪽 앞부분과 같으면 이미 덮인 것이다. 예: 기존 `(store_id, status, created_at)`가 있으면 `(store_id)`와 `(store_id, status)`는 추가하지 않는다. 대신 쿼리가 그 인덱스를 타도록 조건을 고친다
- 컬럼은 같고 순서만 다른 인덱스는 중복이 아니다. 구동 조건의 등호 컬럼이 앞에 오는 쪽을 고른다
- 인덱스는 하나 늘 때마다 그 테이블의 INSERT, UPDATE 비용이 는다. 쓰기가 잦은 테이블이면 이 비용을 "미확정 결정"의 선택지 설명에 적는다
- 반대로 기존 인덱스끼리 왼쪽 앞부분이 겹쳐 하나가 불필요해 보여도 이번 작업에서 지우지 않는다. "범위 밖"에 한 줄로 남긴다

## 기록하는 것

`workspec-template.md`에 있는 형식으로 `WORK-SPEC-{기능명}.sql`에 적는다.

- 구동 인덱스: `SHOW INDEX`의 `Key_name`과 `Seq_in_index` 순서의 컬럼 목록
- `type`, `key`, `rows`, `Extra` 요지와 쓴 바인딩 값. 고쳐서 다시 봤으면 `전 → 후`
- 쿼리 문장 점검에서 걸린 것과 처리
- 신규 컬럼 DDL: 기존 테이블의 문자셋, collation, 코멘트 관례를 `SHOW CREATE TABLE`에서 따라 쓴다
