-- УП 11.01 | Шаг 6/8 | Нагрузочные данные
-- После основного набора и D01-D04. Добавляет +200 клиентов, +500 устройств,
-- +10 000 заказов и +15 000 позиций. Суммарно: 220/530/5/10/10050/15100.

DO $load_preflight$
BEGIN
    IF (SELECT count(*) FROM sc.clients) <> 20
       OR (SELECT count(*) FROM sc.devices) <> 30
       OR (SELECT count(*) FROM sc.employees) <> 5
       OR (SELECT count(*) FROM sc.services) <> 10
       OR (SELECT count(*) FROM sc.orders) <> 50
       OR (SELECT count(*) FROM sc.order_items) <> 100 THEN
        RAISE EXCEPTION 'Нагрузочный блок ожидает исходный основной набор 20/30/5/10/50/100; сначала проверьте состояние БД';
    END IF;
END
$load_preflight$;

INSERT INTO sc.clients(full_name, phone)
SELECT 'Нагрузочный клиент ' || g,
       '+7999' || lpad(g::text, 7, '0')
FROM generate_series(1,200) AS g;

INSERT INTO sc.devices(client_id, kind, brand, model, serial_no)
SELECT 21 + ((g - 1) % 200),
       (ARRAY['ноутбук','телефон','планшет','ТВ','монитор'])[1 + ((g - 1) % 5)],
       'GenBrand', 'BM-' || g, 'BM-SN-' || g
FROM generate_series(1,500) AS g;

-- Сотрудники только 1..4: сотрудник 5 остаётся без заказов.
INSERT INTO sc.orders(device_id, employee_id, status_code, received_on, planned_on, completed_on)
SELECT 31 + ((g - 1) % 500),
       1 + ((g - 1) % 4),
       (ARRAY['accepted','in_progress','completed','cancelled'])[1 + ((g - 1) % 4)],
       CURRENT_DATE - ((g * 7) % 700),
       CURRENT_DATE - ((g * 7) % 700) + 5,
       CASE WHEN ((g - 1) % 4) = 2
            THEN CURRENT_DATE - ((g * 7) % 700) + 6
            ELSE NULL
       END
FROM generate_series(1,10000) AS g;

-- Ровно 15 000 строк: для 5 000 нечётных ID добавляется 2 услуги,
-- для 5 000 чётных ID — 1 услуга (в сумме 15 000 позиций).
INSERT INTO sc.order_items(order_id, service_id, qty, price_at_order)
SELECT o.order_id, s.service_id,
       1 + (o.order_id % 3), s.price
FROM sc.orders o
JOIN sc.services s ON s.service_id IN (1,2,3)
WHERE o.order_id > 50
  AND (o.order_id + s.service_id) % 2 = 0;

DO $load_check$
BEGIN
    IF (SELECT count(*) FROM sc.clients) <> 220
       OR (SELECT count(*) FROM sc.devices) <> 530
       OR (SELECT count(*) FROM sc.employees) <> 5
       OR (SELECT count(*) FROM sc.services) <> 10
       OR (SELECT count(*) FROM sc.orders) <> 10050
       OR (SELECT count(*) FROM sc.order_items) <> 15100 THEN
        RAISE EXCEPTION 'A05 FAILED: итоговые объёмы не совпали с 220/530/5/10/10050/15100';
    END IF;
    IF EXISTS (SELECT 1 FROM sc.orders WHERE employee_id = 5) THEN
        RAISE EXCEPTION 'A05 FAILED: у сотрудника 5 появились заказы';
    END IF;
    IF EXISTS (
        SELECT 1 FROM sc.orders o JOIN sc.devices d USING (device_id)
        WHERE d.client_id = 20
    ) THEN
        RAISE EXCEPTION 'A05 FAILED: у клиента 20 появились заказы';
    END IF;
END
$load_check$;

SELECT 'clients' AS entity, count(*) AS rows_count FROM sc.clients
UNION ALL SELECT 'devices', count(*) FROM sc.devices
UNION ALL SELECT 'employees', count(*) FROM sc.employees
UNION ALL SELECT 'services', count(*) FROM sc.services
UNION ALL SELECT 'orders', count(*) FROM sc.orders
UNION ALL SELECT 'order_items', count(*) FROM sc.order_items
ORDER BY entity;
