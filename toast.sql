
-- удаление тестовых таблиц
DROP TABLE IF EXISTS toast_pglz;
DROP TABLE IF EXISTS toast_lz4;
DROP TABLE IF EXISTS toast_external;

-- создание таблицы с PGLZ
CREATE TABLE toast_pglz (
    id integer,
    payload text
);

ALTER TABLE toast_pglz
ALTER COLUMN payload SET COMPRESSION pglz;

-- создание таблицы с LZ4
CREATE TABLE toast_lz4 (
    id integer,
    payload text
);

ALTER TABLE toast_lz4
ALTER COLUMN payload SET COMPRESSION lz4;

-- создание таблицы без сжатия
CREATE TABLE toast_external (
    id integer,
    payload text
);

ALTER TABLE toast_external
ALTER COLUMN payload SET STORAGE EXTERNAL;

-- заполнение таблиц одинаковыми тестовыми данными
INSERT INTO toast_pglz
SELECT g, repeat(md5(g::text), 100)
FROM generate_series(1, 2000) AS g;

INSERT INTO toast_lz4
SELECT g, repeat(md5(g::text), 100)
FROM generate_series(1, 2000) AS g;

INSERT INTO toast_external
SELECT g, repeat(md5(g::text), 100)
FROM generate_series(1, 2000) AS g;

-- проверка фактически применённого сжатия
SELECT
    'PGLZ' AS method,
    pg_column_compression(payload) AS actual_compression,
    COUNT(*) AS rows_count
FROM toast_pglz
GROUP BY pg_column_compression(payload)

UNION ALL

SELECT
    'LZ4',
    pg_column_compression(payload),
    COUNT(*)
FROM toast_lz4
GROUP BY pg_column_compression(payload)

UNION ALL

SELECT
    'EXTERNAL',
    COALESCE(pg_column_compression(payload), 'no compression'),
    COUNT(*)
FROM toast_external
GROUP BY pg_column_compression(payload);

-- сравнение размеров таблиц
SELECT
    'PGLZ' AS method,
    pg_total_relation_size('toast_pglz') AS total_size_bytes
UNION ALL
SELECT
    'LZ4',
    pg_total_relation_size('toast_lz4')
UNION ALL
SELECT
    'EXTERNAL',
    pg_total_relation_size('toast_external');

-- измерение времени выполнения запросов
EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(LENGTH(payload))
FROM toast_pglz;

EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(LENGTH(payload))
FROM toast_lz4;

EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(LENGTH(payload))
FROM toast_external;

-- повторные измерения: 3 прогревочных и 10 основных запусков
DO $$
DECLARE
    tbl TEXT;
    i INTEGER;
    t_start TIMESTAMP;
    total_ms DOUBLE PRECISION;
    result BIGINT;
BEGIN
    FOREACH tbl IN ARRAY ARRAY[
        'toast_pglz',
        'toast_lz4',
        'toast_external'
    ]
    LOOP
        total_ms := 0;

        FOR i IN 1..3 LOOP
            EXECUTE format(
                'SELECT SUM(LENGTH(payload)) FROM %I',
                tbl
            ) INTO result;
        END LOOP;

        FOR i IN 1..10 LOOP
            t_start := clock_timestamp();

            EXECUTE format(
                'SELECT SUM(LENGTH(payload)) FROM %I',
                tbl
            ) INTO result;

            total_ms := total_ms +
                EXTRACT(EPOCH FROM (clock_timestamp() - t_start)) * 1000;
        END LOOP;

        RAISE NOTICE '%: среднее время = % мс',
            tbl, ROUND((total_ms / 10)::NUMERIC, 3);
    END LOOP;
END $$;