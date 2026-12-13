-- УП 11.01 | Шаг 3/8 | Основной демонстрационный набор данных
-- Итоговые объёмы: 20 клиентов / 30 устройств / 5 сотрудников / 10 услуг /
-- 50 заказов / 100 позиций. Даты рассчитываются относительно CURRENT_DATE.

DO $seed_preflight$
BEGIN
    IF current_database() <> 'service_center' OR to_regclass('sc.clients') IS NULL THEN
        RAISE EXCEPTION 'Сначала выполните 01_create_database.sql и 02_schema.sql в БД service_center';
    END IF;
    IF (SELECT count(*) FROM sc.clients) <> 0
       OR (SELECT count(*) FROM sc.devices) <> 0
       OR (SELECT count(*) FROM sc.employees) <> 0
       OR (SELECT count(*) FROM sc.services) <> 0
       OR (SELECT count(*) FROM sc.orders) <> 0
       OR (SELECT count(*) FROM sc.order_items) <> 0 THEN
        RAISE EXCEPTION 'Основные таблицы не пусты. Наполнение рассчитано на новую схему.';
    END IF;
END
$seed_preflight$;

INSERT INTO sc.clients(full_name, phone, email) VALUES
('Иванов Иван Иванович','+79000000001','ivanov@example.test'),
('Петрова Анна Сергеевна','+79000000002','petrova@example.test'),
('Сидоров Пётр Алексеевич','+79000000003',NULL),
('Кузнецова Мария Олеговна','+79000000004','kuz@example.test'),
('Смирнов Олег Викторович','+79000000005',NULL),
('Волкова Елена Дмитриевна','+79000000006','volkova@example.test'),
('Морозов Дмитрий Игоревич','+79000000007',NULL),
('Новикова Ольга Павловна','+79000000008','novikova@example.test'),
('Фёдоров Артём Николаевич','+79000000009',NULL),
('Соколова Ирина Валерьевна','+79000000010','sokolova@example.test'),
('Михайлов Сергей Петрович','+79000000011',NULL),
('Егорова Наталья Ивановна','+79000000012','egorova@example.test'),
('Павлов Андрей Сергеевич','+79000000013',NULL),
('Романова Татьяна Юрьевна','+79000000014','romanova@example.test'),
('Козлов Виктор Михайлович','+79000000015',NULL),
('Лебедева Светлана Олеговна','+79000000016','lebedeva@example.test'),
('Захаров Максим Андреевич','+79000000017',NULL),
('Никитина Юлия Викторовна','+79000000018','nikitina@example.test'),
('Орлов Павел Дмитриевич','+79000000019',NULL),
('Гусева Анна Максимовна','+79000000020','guseva@example.test');

INSERT INTO sc.employees(full_name, position, phone, is_active) VALUES
('Белов Артур Игоревич','Мастер','+79110000001',true),
('Громова Ирина Павловна','Мастер','+79110000002',true),
('Дьяков Николай Сергеевич','Инженер','+79110000003',true),
('Ершова Полина Андреевна','Приёмщик','+79110000004',true),
('Жуков Роман Викторович','Стажёр','+79110000005',false);

INSERT INTO sc.services(name, price) VALUES
('Диагностика',1500.00),
('Замена экрана',8500.00),
('Замена аккумулятора',3200.00),
('Чистка от пыли',2000.00),
('Переустановка ОС',2500.00),
('Замена термопасты',1800.00),
('Восстановление данных',6000.00),
('Ремонт разъёма питания',4500.00),
('Замена клавиатуры',5200.00),
('Профилактика',1200.00);

-- 30 устройств: клиенты 1..10 получают по два, 11..20 — по одному.
INSERT INTO sc.devices(client_id, kind, brand, model, serial_no)
SELECT 1 + ((g - 1) % 20),
       (ARRAY['ноутбук','телефон','планшет','ТВ','монитор'])[1 + ((g - 1) % 5)],
       (ARRAY['Lenovo','Samsung','Apple','LG','HP','Xiaomi'])[1 + ((g - 1) % 6)],
       'Model-' || g,
       'SN-' || lpad(g::text, 6, '0')
FROM generate_series(1, 30) AS g;

-- 50 заказов. Устройство клиента 20 (device_id=20) исключено.
-- Используются сотрудники 1..4; сотрудник 5 остаётся без назначенных заказов.
-- Статусы равномерно распределены; завершённые имеют completed_on.
INSERT INTO sc.orders(device_id, employee_id, status_code, received_on, planned_on, completed_on)
SELECT CASE WHEN (((g - 1) % 29) + 1) >= 20
            THEN (((g - 1) % 29) + 2)
            ELSE (((g - 1) % 29) + 1)
       END,
       1 + ((g - 1) % 4),
       (ARRAY['accepted','in_progress','completed','cancelled'])[1 + ((g - 1) % 4)],
       CURRENT_DATE - ((g - 1) % 30),
       CURRENT_DATE - ((g - 1) % 30) + 3,
       CASE WHEN ((g - 1) % 4) = 2
            THEN CURRENT_DATE - ((g - 1) % 30) + 2
            ELSE NULL
       END
FROM generate_series(1, 50) AS g;

-- Ровно две разные услуги в каждом из 50 заказов: всего 100 позиций.
INSERT INTO sc.order_items(order_id, service_id, qty, price_at_order)
SELECT o.order_id, s.service_id,
       1 + ((o.order_id + s.service_id) % 3), s.price
FROM sc.orders o
JOIN sc.services s ON s.service_id = 1 + ((o.order_id - 1) % 2);

INSERT INTO sc.order_items(order_id, service_id, qty, price_at_order)
SELECT o.order_id, s.service_id, 1 + (o.order_id % 2), s.price
FROM sc.orders o
JOIN sc.services s ON s.service_id = 3 + ((o.order_id - 1) % 8);

DO $seed_check$
BEGIN
    IF (SELECT count(*) FROM sc.clients) <> 20
       OR (SELECT count(*) FROM sc.devices) <> 30
       OR (SELECT count(*) FROM sc.employees) <> 5
       OR (SELECT count(*) FROM sc.services) <> 10
       OR (SELECT count(*) FROM sc.orders) <> 50
       OR (SELECT count(*) FROM sc.order_items) <> 100 THEN
        RAISE EXCEPTION 'A05: основной набор не соответствует объёмам 20/30/5/10/50/100';
    END IF;
    IF EXISTS (SELECT 1 FROM sc.orders o JOIN sc.devices d USING (device_id) WHERE d.client_id = 20) THEN
        RAISE EXCEPTION 'A05: клиент 20 должен остаться без заказов';
    END IF;
    IF EXISTS (SELECT 1 FROM sc.orders WHERE employee_id = 5) THEN
        RAISE EXCEPTION 'A05: сотрудник 5 должен остаться без заказов';
    END IF;
    IF (SELECT count(DISTINCT status_code) FROM sc.orders) <> 4 THEN
        RAISE EXCEPTION 'A05: в основном наборе должны присутствовать все четыре статуса';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM sc.devices d JOIN sc.orders o USING (device_id)
        GROUP BY d.client_id HAVING count(*) > 1
    ) THEN
        RAISE EXCEPTION 'A05: нет клиента с несколькими заказами';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM sc.orders
        WHERE status_code IN ('accepted','in_progress') AND planned_on < CURRENT_DATE
    ) THEN
        RAISE EXCEPTION 'A05: нет просроченного активного заказа';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM sc.orders WHERE status_code = 'completed'
        GROUP BY employee_id HAVING count(*) >= 5
    ) THEN
        RAISE EXCEPTION 'A05/Q06: нет сотрудника с пятью завершёнными заказами';
    END IF;
END
$seed_check$;

SELECT 'clients' AS entity, count(*) AS rows_count FROM sc.clients
UNION ALL SELECT 'devices', count(*) FROM sc.devices
UNION ALL SELECT 'employees', count(*) FROM sc.employees
UNION ALL SELECT 'services', count(*) FROM sc.services
UNION ALL SELECT 'orders', count(*) FROM sc.orders
UNION ALL SELECT 'order_items', count(*) FROM sc.order_items
ORDER BY entity;
