-- УП 11.01 | Шаг 7/8 | ANALYZE, планы до/после, три индекса I01-I03
-- Выполнять ПОСЛЕ 06_benchmark_data.sql.
-- Сохраните два первых EXPLAIN в evidence/plans_before.txt,
-- два следующих — в evidence/plans_after.txt (через экспорт/копирование результатов клиента).
-- Не отключайте seqscan и не меняйте параметры планировщика.

DO $index_preflight$
BEGIN
    IF (SELECT count(*) FROM sc.orders) < 10000 THEN
        RAISE EXCEPTION 'Для сравнения планов требуется не менее 10 000 заказов';
    END IF;
    IF EXISTS (
        SELECT 1 FROM pg_indexes
        WHERE schemaname='sc'
          AND indexname IN ('idx_orders_device_id','idx_orders_planned_on','idx_orders_status_received')
    ) THEN
        RAISE EXCEPTION 'Один или несколько индексов I01-I03 уже существуют. Запускайте блок на новой подготовленной БД.';
    END IF;
END
$index_preflight$;

ANALYZE sc.orders;
ANALYZE sc.devices;

DROP TABLE IF EXISTS pg_temp.plan_q01_before;
DROP TABLE IF EXISTS pg_temp.plan_q03_before;
CREATE TEMP TABLE plan_q01_before AS
SELECT order_id, received_on
FROM sc.orders
WHERE status_code IN ('accepted','in_progress')
  AND received_on BETWEEN CURRENT_DATE - 350 AND CURRENT_DATE - 320;
CREATE TEMP TABLE plan_q03_before AS
SELECT o.order_id, o.received_on, d.device_id
FROM sc.orders o
JOIN sc.devices d ON d.device_id = o.device_id
WHERE o.device_id BETWEEN 100 AND 150;

-- PLAN BEFORE #1 (тот же запрос повторяется после индексации).
EXPLAIN (ANALYZE, BUFFERS, VERBOSE)
SELECT order_id, received_on
FROM sc.orders
WHERE status_code IN ('accepted','in_progress')
  AND received_on BETWEEN CURRENT_DATE - 350 AND CURRENT_DATE - 320
ORDER BY received_on, order_id;

-- PLAN BEFORE #2.
EXPLAIN (ANALYZE, BUFFERS, VERBOSE)
SELECT o.order_id, o.received_on, d.device_id
FROM sc.orders o
JOIN sc.devices d ON d.device_id = o.device_id
WHERE o.device_id BETWEEN 100 AND 150
ORDER BY o.device_id, o.order_id;

-- I01. Индекс внешнего ключа orders.device_id для соединения Q03.
CREATE INDEX idx_orders_device_id ON sc.orders(device_id);
-- I02. Индекс плановой даты orders.planned_on для поиска просроченных заказов (Q08).
CREATE INDEX idx_orders_planned_on ON sc.orders(planned_on);
-- I03. Составной индекс под фильтр по статусу и диапазон/сортировку по дате.
CREATE INDEX idx_orders_status_received ON sc.orders(status_code, received_on);

ANALYZE sc.orders;
ANALYZE sc.devices;

-- PLAN AFTER #1: условия и сортировка полностью совпадают с PLAN BEFORE #1.
EXPLAIN (ANALYZE, BUFFERS, VERBOSE)
SELECT order_id, received_on
FROM sc.orders
WHERE status_code IN ('accepted','in_progress')
  AND received_on BETWEEN CURRENT_DATE - 350 AND CURRENT_DATE - 320
ORDER BY received_on, order_id;

-- PLAN AFTER #2: условия и сортировка полностью совпадают с PLAN BEFORE #2.
EXPLAIN (ANALYZE, BUFFERS, VERBOSE)
SELECT o.order_id, o.received_on, d.device_id
FROM sc.orders o
JOIN sc.devices d ON d.device_id = o.device_id
WHERE o.device_id BETWEEN 100 AND 150
ORDER BY o.device_id, o.order_id;

-- A09. Проверка неизменности результатов запросов до/после индексации.
DO $plan_result_check$
BEGIN
    IF EXISTS (
        SELECT order_id, received_on FROM pg_temp.plan_q01_before
        EXCEPT ALL
        SELECT order_id, received_on FROM sc.orders
        WHERE status_code IN ('accepted','in_progress')
          AND received_on BETWEEN CURRENT_DATE - 350 AND CURRENT_DATE - 320
    ) OR EXISTS (
        SELECT order_id, received_on FROM sc.orders
        WHERE status_code IN ('accepted','in_progress')
          AND received_on BETWEEN CURRENT_DATE - 350 AND CURRENT_DATE - 320
        EXCEPT ALL
        SELECT order_id, received_on FROM pg_temp.plan_q01_before
    ) THEN
        RAISE EXCEPTION 'A09 FAILED: результаты запроса 1 до/после индексации различаются';
    END IF;

    IF EXISTS (
        SELECT order_id, received_on, device_id FROM pg_temp.plan_q03_before
        EXCEPT ALL
        SELECT o.order_id, o.received_on, d.device_id
        FROM sc.orders o JOIN sc.devices d ON d.device_id = o.device_id
        WHERE o.device_id BETWEEN 100 AND 150
    ) OR EXISTS (
        SELECT o.order_id, o.received_on, d.device_id
        FROM sc.orders o JOIN sc.devices d ON d.device_id = o.device_id
        WHERE o.device_id BETWEEN 100 AND 150
        EXCEPT ALL
        SELECT order_id, received_on, device_id FROM pg_temp.plan_q03_before
    ) THEN
        RAISE EXCEPTION 'A09 FAILED: результаты запроса 2 до/после индексации различаются';
    END IF;
    RAISE NOTICE 'A09 PASS: результаты двух запросов до/после индексации совпадают';
END
$plan_result_check$;

DROP TABLE pg_temp.plan_q01_before;
DROP TABLE pg_temp.plan_q03_before;

-- Каталог созданных индексов (для evidence и отчёта).
SELECT schemaname, tablename, indexname, indexdef
FROM pg_indexes
WHERE schemaname = 'sc'
ORDER BY tablename, indexname;
