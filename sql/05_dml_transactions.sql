-- УП 11.01 | Шаг 5/8 | D01-D04: транзакции и тестовые записи
-- Выполнять после 03_seed.sql. Основной набор не изменяется.

DROP TABLE IF EXISTS pg_temp.dml_test_order;
CREATE TEMP TABLE dml_test_order(order_id integer PRIMARY KEY) ON COMMIT PRESERVE ROWS;

-- D01. Создать тестовый заказ и две позиции атомарно; COMMIT.
BEGIN;
WITH inserted_order AS (
    INSERT INTO sc.orders(device_id, employee_id, status_code, received_on, planned_on)
    VALUES (1, 1, 'accepted', CURRENT_DATE, CURRENT_DATE + 3)
    RETURNING order_id
)
INSERT INTO pg_temp.dml_test_order(order_id)
SELECT order_id FROM inserted_order;

INSERT INTO sc.order_items(order_id, service_id, qty, price_at_order)
SELECT t.order_id, s.service_id, 1, s.price
FROM pg_temp.dml_test_order t
JOIN sc.services s ON s.service_id IN (1,2);
COMMIT;

DO $d01_check$
BEGIN
    IF (SELECT count(*) FROM pg_temp.dml_test_order) <> 1
       OR (SELECT count(*) FROM sc.order_items
           WHERE order_id = (SELECT order_id FROM pg_temp.dml_test_order)) <> 2 THEN
        RAISE EXCEPTION 'D01 FAILED: тестовый заказ и две позиции не созданы';
    END IF;
END
$d01_check$;

-- D02. Перевести тестовый заказ в completed и указать фактическую дату.
BEGIN;
UPDATE sc.orders o
SET status_code = 'completed',
    completed_on = GREATEST(o.received_on, CURRENT_DATE)
FROM pg_temp.dml_test_order t
WHERE o.order_id = t.order_id;
COMMIT;

DO $d02_check$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM sc.orders o
        JOIN pg_temp.dml_test_order t USING (order_id)
        WHERE o.status_code = 'completed' AND o.completed_on IS NOT NULL
    ) THEN
        RAISE EXCEPTION 'D02 FAILED: статус и дата завершения не обновлены';
    END IF;
END
$d02_check$;

-- D03. Удалить только созданную тестовую запись; позиции удаляются ON DELETE CASCADE.
BEGIN;
DELETE FROM sc.orders o
USING pg_temp.dml_test_order t
WHERE o.order_id = t.order_id;
COMMIT;

DO $d03_check$
BEGIN
    IF EXISTS (SELECT 1 FROM sc.orders o JOIN pg_temp.dml_test_order t USING (order_id))
       OR EXISTS (SELECT 1 FROM sc.order_items oi JOIN pg_temp.dml_test_order t USING (order_id)) THEN
        RAISE EXCEPTION 'D03 FAILED: тестовый заказ или его позиции остались';
    END IF;
END
$d03_check$;

-- D04. Изменить цену внутри транзакции, выполнить ROLLBACK и проверить исходное значение.
DROP TABLE IF EXISTS pg_temp.dml_price_snapshot;
CREATE TEMP TABLE dml_price_snapshot AS
SELECT service_id, price AS original_price
FROM sc.services WHERE service_id = 1;

BEGIN;
UPDATE sc.services SET price = price + 100 WHERE service_id = 1;
SELECT service_id, price AS temporary_price FROM sc.services WHERE service_id = 1;
ROLLBACK;

DO $d04_check$
BEGIN
    IF EXISTS (
        SELECT 1 FROM pg_temp.dml_price_snapshot snap
        JOIN sc.services s USING (service_id)
        WHERE snap.original_price <> s.price
    ) THEN
        RAISE EXCEPTION 'D04 FAILED: ROLLBACK не восстановил исходную цену';
    END IF;
    RAISE NOTICE 'D04 PASS: исходная цена восстановлена';
END
$d04_check$;

DROP TABLE pg_temp.dml_price_snapshot;
DROP TABLE pg_temp.dml_test_order;
