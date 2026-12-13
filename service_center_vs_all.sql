-- ЕДИНЫЙ СЦЕНАРИЙ ДЛЯ VISUAL STUDIO / PostgreSQL
-- Сначала отдельно выполните sql/01_create_database.sql в БД postgres.
-- Затем подключитесь к service_center и выполните этот файл целиком.
-- Негативные тесты, тесты ролей и backup/restore запускаются отдельно по README.



-- ======================== BEGIN sql/02_schema.sql ========================
-- УП 11.01 | Шаг 2/8 | Физическая модель: схема, 7 таблиц, ключи, ограничения
-- Выполнять в БД service_center под владельцем БД.
-- Скрипт рассчитан на ЧИСТУЮ учебную БД. Ничего существующего не удаляет.

DO $preflight$
BEGIN
    IF current_database() <> 'service_center' THEN
        RAISE EXCEPTION 'Подключена БД "%", требуется "service_center"', current_database();
    END IF;
    IF EXISTS (SELECT 1 FROM pg_namespace WHERE nspname = 'sc') THEN
        RAISE EXCEPTION 'Схема sc уже существует. Не удаляйте её автоматически; используйте новую пустую БД или проверьте существующий проект.';
    END IF;
END
$preflight$;

CREATE SCHEMA sc;

CREATE TABLE sc.order_statuses (
    status_code text PRIMARY KEY,
    title       text NOT NULL UNIQUE,
    CONSTRAINT chk_order_statuses_code
        CHECK (status_code IN ('accepted', 'in_progress', 'completed', 'cancelled'))
);

CREATE TABLE sc.clients (
    client_id  integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name  text NOT NULL,
    phone      text NOT NULL UNIQUE,
    email      text,
    created_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT chk_clients_full_name CHECK (length(btrim(full_name)) > 0),
    CONSTRAINT chk_clients_phone CHECK (length(btrim(phone)) > 0)
);

CREATE TABLE sc.devices (
    device_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    client_id integer NOT NULL
        REFERENCES sc.clients(client_id) ON DELETE RESTRICT ON UPDATE CASCADE,
    kind      text NOT NULL,
    brand     text NOT NULL,
    model     text NOT NULL,
    serial_no text UNIQUE,
    CONSTRAINT chk_devices_kind CHECK (length(btrim(kind)) > 0),
    CONSTRAINT chk_devices_brand CHECK (length(btrim(brand)) > 0),
    CONSTRAINT chk_devices_model CHECK (length(btrim(model)) > 0)
);

CREATE TABLE sc.employees (
    employee_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name   text NOT NULL,
    position    text NOT NULL,
    phone       text UNIQUE,
    is_active   boolean NOT NULL DEFAULT true,
    CONSTRAINT chk_employees_full_name CHECK (length(btrim(full_name)) > 0)
);

CREATE TABLE sc.services (
    service_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name       text NOT NULL UNIQUE,
    price      numeric(12,2) NOT NULL,
    is_active  boolean NOT NULL DEFAULT true,
    CONSTRAINT chk_services_name CHECK (length(btrim(name)) > 0),
    CONSTRAINT chk_services_price CHECK (price >= 0)
);

CREATE TABLE sc.orders (
    order_id     integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    device_id    integer NOT NULL
        REFERENCES sc.devices(device_id) ON DELETE RESTRICT ON UPDATE CASCADE,
    employee_id  integer NOT NULL
        REFERENCES sc.employees(employee_id) ON DELETE RESTRICT ON UPDATE CASCADE,
    status_code  text NOT NULL DEFAULT 'accepted'
        REFERENCES sc.order_statuses(status_code) ON DELETE RESTRICT,
    received_on  date NOT NULL,
    planned_on   date,
    completed_on date,
    created_at   timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT chk_orders_planned_date
        CHECK (planned_on IS NULL OR planned_on >= received_on),
    CONSTRAINT chk_orders_completed_date
        CHECK (completed_on IS NULL OR completed_on >= received_on),
    CONSTRAINT chk_orders_completed_status_date
        CHECK (
            (status_code = 'completed' AND completed_on IS NOT NULL)
            OR
            (status_code <> 'completed' AND completed_on IS NULL)
        )
);

CREATE TABLE sc.order_items (
    order_id       integer NOT NULL
        REFERENCES sc.orders(order_id) ON DELETE CASCADE,
    service_id     integer NOT NULL
        REFERENCES sc.services(service_id) ON DELETE RESTRICT,
    qty            integer NOT NULL,
    price_at_order numeric(12,2) NOT NULL,
    CONSTRAINT pk_order_items PRIMARY KEY (order_id, service_id),
    CONSTRAINT chk_order_items_qty CHECK (qty > 0),
    CONSTRAINT chk_order_items_price CHECK (price_at_order >= 0)
);

-- Базовые индексы для FK. Не входят в три дополнительных индекса I01-I03.
CREATE INDEX idx_devices_client_id ON sc.devices(client_id);
CREATE INDEX idx_orders_employee_id ON sc.orders(employee_id);

-- Справочник статусов.
INSERT INTO sc.order_statuses(status_code, title) VALUES
    ('accepted',    'Принят'),
    ('in_progress', 'Выполняется'),
    ('completed',   'Завершён'),
    ('cancelled',   'Отменён');

-- Комментарии — машинно-читаемая часть словаря данных в каталоге PostgreSQL.
COMMENT ON SCHEMA sc IS 'Рабочая схема учебной базы данных сервисного центра';
COMMENT ON TABLE sc.order_statuses IS 'Справочник четырёх допустимых статусов заказов';
COMMENT ON TABLE sc.clients IS 'Клиенты сервисного центра';
COMMENT ON TABLE sc.devices IS 'Устройства, принадлежащие клиентам';
COMMENT ON TABLE sc.employees IS 'Сотрудники сервисного центра';
COMMENT ON TABLE sc.services IS 'Каталог услуг с текущей стоимостью';
COMMENT ON TABLE sc.orders IS 'Заказы на ремонт устройств';
COMMENT ON TABLE sc.order_items IS 'Позиции заказов; связующая таблица M:N для заказов и услуг';
COMMENT ON COLUMN sc.order_items.price_at_order IS 'Историческая цена услуги на момент оформления позиции';
COMMENT ON COLUMN sc.orders.completed_on IS 'Фактическая дата завершения; обязательна для completed';
COMMENT ON COLUMN sc.orders.planned_on IS 'Плановая дата завершения; не ранее даты приёма';
COMMENT ON COLUMN sc.services.price IS 'Текущая стоимость услуги, NUMERIC(12,2)';
COMMENT ON COLUMN sc.order_items.qty IS 'Количество услуги в заказе, строго больше нуля';

DO $schema_check$
DECLARE
    v_tables integer;
    v_pk integer;
BEGIN
    SELECT count(*) INTO v_tables
    FROM information_schema.tables
    WHERE table_schema = 'sc' AND table_type = 'BASE TABLE';
    SELECT count(*) INTO v_pk
    FROM pg_constraint c
    JOIN pg_namespace n ON n.oid = c.connamespace
    WHERE n.nspname = 'sc' AND c.contype = 'p';
    IF v_tables <> 7 OR v_pk <> 7 THEN
        RAISE EXCEPTION 'Проверка схемы не пройдена: таблиц %, первичных ключей % (ожидалось 7/7)', v_tables, v_pk;
    END IF;
END
$schema_check$;

-- ======================== END sql/02_schema.sql ==========================


-- ======================== BEGIN sql/03_seed.sql ========================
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

-- ======================== END sql/03_seed.sql ==========================


-- ======================== BEGIN sql/04_queries.sql ========================
-- УП 11.01 | Шаг 4/8 | Обязательные выборки Q01-Q10
-- Выполнять после 03_seed.sql. Запросы используют текущую дату, чтобы оставаться актуальными.

-- Q01. Активные заказы за последние 30 дней с сортировкой по дате.
SELECT order_id, received_on, status_code, employee_id
FROM sc.orders
WHERE status_code IN ('accepted','in_progress')
  AND received_on BETWEEN CURRENT_DATE - 30 AND CURRENT_DATE
ORDER BY received_on, order_id;

-- Q02. Поиск клиента или устройства по части имени/серийного номера (ILIKE).
SELECT 'client' AS source_type, client_id AS id, full_name AS matched_value
FROM sc.clients WHERE full_name ILIKE '%иван%'
UNION ALL
SELECT 'device', device_id, serial_no
FROM sc.devices WHERE serial_no ILIKE '%00001%';

-- Q03. Заказы с клиентом, устройством и ответственным сотрудником (4 таблицы).
SELECT o.order_id, c.full_name AS client,
       d.brand || ' ' || d.model AS device,
       e.full_name AS employee, o.status_code, o.received_on
FROM sc.orders o
JOIN sc.devices d ON d.device_id = o.device_id
JOIN sc.clients c ON c.client_id = d.client_id
JOIN sc.employees e ON e.employee_id = o.employee_id
ORDER BY o.order_id;

-- Q04. Все клиенты, включая клиентов без заказов (LEFT JOIN + COUNT).
SELECT c.client_id, c.full_name, count(o.order_id) AS orders_count
FROM sc.clients c
LEFT JOIN sc.devices d ON d.client_id = c.client_id
LEFT JOIN sc.orders o ON o.device_id = d.device_id
GROUP BY c.client_id, c.full_name
ORDER BY orders_count, c.client_id;

-- Q05. Стоимость каждого заказа по qty * price_at_order, включая пустые заказы.
SELECT o.order_id,
       coalesce(sum(oi.qty * oi.price_at_order), 0)::numeric(14,2) AS order_total
FROM sc.orders o
LEFT JOIN sc.order_items oi ON oi.order_id = o.order_id
GROUP BY o.order_id
ORDER BY o.order_id;

-- Q06. Сотрудники, обработавшие не менее пяти завершённых заказов.
SELECT e.employee_id, e.full_name, count(o.order_id) AS completed_count
FROM sc.employees e
JOIN sc.orders o ON o.employee_id = e.employee_id
WHERE o.status_code = 'completed'
GROUP BY e.employee_id, e.full_name
HAVING count(o.order_id) >= 5
ORDER BY completed_count DESC, e.employee_id;

-- Q07. Заказы дороже средней стоимости заказов, имеющих позиции (CTE + AVG).
WITH order_totals AS (
    SELECT o.order_id, sum(oi.qty * oi.price_at_order) AS total
    FROM sc.orders o
    JOIN sc.order_items oi ON oi.order_id = o.order_id
    GROUP BY o.order_id
), average_total AS (
    SELECT avg(total) AS average_value FROM order_totals
)
SELECT ot.order_id, ot.total
FROM order_totals ot
CROSS JOIN average_total av
WHERE ot.total > av.average_value
ORDER BY ot.total DESC, ot.order_id;

-- Q08. Просроченные незавершённые заказы.
SELECT order_id, planned_on, status_code
FROM sc.orders
WHERE planned_on IS NOT NULL
  AND planned_on < CURRENT_DATE
  AND status_code IN ('accepted','in_progress')
ORDER BY planned_on, order_id;

-- Q09. Пять наиболее востребованных услуг по суммарному количеству.
SELECT s.service_id, s.name, sum(oi.qty) AS quantity_total
FROM sc.order_items oi
JOIN sc.services s ON s.service_id = oi.service_id
GROUP BY s.service_id, s.name
ORDER BY quantity_total DESC, s.service_id
LIMIT 5;

-- Q10. Сводка за текущий месяц: количество по статусам и стоимость завершённых.
WITH monthly_orders AS (
    SELECT o.order_id, o.status_code
    FROM sc.orders o
    WHERE o.received_on >= date_trunc('month', CURRENT_DATE)::date
      AND o.received_on <  (date_trunc('month', CURRENT_DATE) + interval '1 month')::date
), order_totals AS (
    SELECT oi.order_id, sum(oi.qty * oi.price_at_order) AS total
    FROM sc.order_items oi
    GROUP BY oi.order_id
)
SELECT mo.status_code,
       count(*) AS orders_count,
       coalesce(sum(CASE WHEN mo.status_code = 'completed' THEN ot.total ELSE 0 END), 0)::numeric(16,2)
           AS completed_orders_total
FROM monthly_orders mo
LEFT JOIN order_totals ot ON ot.order_id = mo.order_id
GROUP BY mo.status_code
ORDER BY mo.status_code;

-- ======================== END sql/04_queries.sql ==========================


-- ======================== BEGIN sql/05_dml_transactions.sql ========================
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

-- ======================== END sql/05_dml_transactions.sql ==========================


-- ======================== BEGIN sql/06_benchmark_data.sql ========================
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

-- ======================== END sql/06_benchmark_data.sql ==========================


-- ======================== BEGIN sql/07_indexes.sql ========================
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

-- ======================== END sql/07_indexes.sql ==========================


-- ======================== BEGIN sql/08_roles.sql ========================
-- УП 11.01 | Шаг 8/8 | Минимальные права ролей оператора и наблюдателя
-- Выполнять под владельцем БД/администратором с CREATEROLE.
-- Роли намеренно уникальны для проекта. Если имя уже существует, остановитесь и
-- согласуйте другое уникальное имя; этот скрипт не изменяет существующие роли.
-- Пароли здесь не задаются и в материалы проекта не записываются.

DO $role_preflight$
BEGIN
    IF current_database() <> 'service_center' THEN
        RAISE EXCEPTION 'Подключитесь к БД service_center';
    END IF;
    IF to_regnamespace('sc') IS NULL THEN
        RAISE EXCEPTION 'Схема sc не найдена';
    END IF;
    IF EXISTS (
        SELECT 1 FROM pg_roles
        WHERE rolname IN ('sc_operator_up1101','sc_observer_up1101')
    ) THEN
        RAISE EXCEPTION 'Проектная роль уже существует. Не изменяйте её автоматически; выберите свободное уникальное имя или проверьте владельца.';
    END IF;
END
$role_preflight$;

CREATE ROLE sc_operator_up1101
    LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS;
CREATE ROLE sc_observer_up1101
    LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS;

-- PUBLIC: закрыть подключение/временные таблицы в этой БД; убрать DDL
-- из стандартной схемы public и полностью закрыть проектную схему sc.
-- Для этой команды нужен владелец схемы public либо администратор PostgreSQL.
REVOKE CONNECT, TEMPORARY ON DATABASE service_center FROM PUBLIC;
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
REVOKE ALL ON SCHEMA sc FROM PUBLIC;

GRANT CONNECT ON DATABASE service_center TO sc_operator_up1101, sc_observer_up1101;
GRANT USAGE ON SCHEMA sc TO sc_operator_up1101, sc_observer_up1101;

-- Обе роли читают все рабочие таблицы.
GRANT SELECT ON ALL TABLES IN SCHEMA sc TO sc_operator_up1101, sc_observer_up1101;

-- Оператор изменяет только заказы и позиции. Для IDENTITY нужны права на sequence.
GRANT INSERT, UPDATE ON sc.orders, sc.order_items TO sc_operator_up1101;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA sc TO sc_operator_up1101;

-- Проверка прав PUBLIC и матрицы доступа.
DO $role_acl_check$
BEGIN
    IF NOT has_database_privilege('sc_operator_up1101','service_center','CONNECT')
       OR NOT has_database_privilege('sc_observer_up1101','service_center','CONNECT') THEN
        RAISE EXCEPTION 'A10/A11: отсутствует CONNECT';
    END IF;
    IF NOT has_schema_privilege('sc_operator_up1101','sc','USAGE')
       OR NOT has_schema_privilege('sc_observer_up1101','sc','USAGE') THEN
        RAISE EXCEPTION 'A10/A11: отсутствует USAGE схемы sc';
    END IF;
    IF NOT has_table_privilege('sc_operator_up1101','sc.orders','SELECT')
       OR NOT has_table_privilege('sc_operator_up1101','sc.orders','INSERT')
       OR NOT has_table_privilege('sc_operator_up1101','sc.orders','UPDATE')
       OR NOT has_table_privilege('sc_operator_up1101','sc.order_items','INSERT')
       OR NOT has_table_privilege('sc_operator_up1101','sc.order_items','UPDATE')
       OR has_table_privilege('sc_operator_up1101','sc.orders','DELETE')
       OR has_table_privilege('sc_operator_up1101','sc.order_items','DELETE')
       OR has_table_privilege('sc_operator_up1101','sc.clients','INSERT')
       OR has_table_privilege('sc_operator_up1101','sc.clients','UPDATE')
       OR has_table_privilege('sc_operator_up1101','sc.devices','UPDATE')
       OR has_table_privilege('sc_operator_up1101','sc.employees','UPDATE')
       OR has_table_privilege('sc_operator_up1101','sc.services','UPDATE')
       OR has_table_privilege('sc_operator_up1101','sc.order_statuses','UPDATE')
       OR EXISTS (SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
                  WHERE n.nspname='sc' AND c.relkind IN ('r','p','S','v','m','f')
                    AND (has_table_privilege('sc_operator_up1101',c.oid,'DELETE')
                      OR has_table_privilege('sc_operator_up1101',c.oid,'TRUNCATE')
                      OR has_table_privilege('sc_operator_up1101',c.oid,'REFERENCES')
                      OR has_table_privilege('sc_operator_up1101',c.oid,'TRIGGER')))
       OR has_schema_privilege('sc_operator_up1101','sc','CREATE')
       OR has_schema_privilege('sc_operator_up1101','public','CREATE') THEN
        RAISE EXCEPTION 'A10: права оператора не соответствуют матрице';
    END IF;
    IF NOT has_table_privilege('sc_observer_up1101','sc.clients','SELECT')
       OR NOT has_table_privilege('sc_observer_up1101','sc.orders','SELECT')
       OR has_table_privilege('sc_observer_up1101','sc.orders','INSERT')
       OR has_table_privilege('sc_observer_up1101','sc.orders','UPDATE')
       OR has_table_privilege('sc_observer_up1101','sc.orders','DELETE')
       OR has_table_privilege('sc_observer_up1101','sc.order_items','INSERT')
       OR has_table_privilege('sc_observer_up1101','sc.order_items','UPDATE')
       OR has_table_privilege('sc_observer_up1101','sc.orders','TRUNCATE')
       OR EXISTS (SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
                  WHERE n.nspname='sc' AND c.relkind IN ('r','p','S','v','m','f')
                    AND (has_table_privilege('sc_observer_up1101',c.oid,'INSERT')
                      OR has_table_privilege('sc_observer_up1101',c.oid,'UPDATE')
                      OR has_table_privilege('sc_observer_up1101',c.oid,'DELETE')
                      OR has_table_privilege('sc_observer_up1101',c.oid,'TRUNCATE')
                      OR has_table_privilege('sc_observer_up1101',c.oid,'REFERENCES')
                      OR has_table_privilege('sc_observer_up1101',c.oid,'TRIGGER')))
       OR has_schema_privilege('sc_observer_up1101','sc','CREATE')
       OR has_schema_privilege('sc_observer_up1101','public','CREATE') THEN
        RAISE EXCEPTION 'A11: права наблюдателя не соответствуют матрице';
    END IF;
    IF NOT has_sequence_privilege('sc_operator_up1101','sc.clients_client_id_seq','USAGE')
       OR has_sequence_privilege('sc_observer_up1101','sc.clients_client_id_seq','USAGE') THEN
        RAISE EXCEPTION 'A10/A11: права на последовательности не соответствуют матрице';
    END IF;
    IF EXISTS (
        SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
        WHERE n.nspname='sc' AND c.relkind='S'
          AND NOT has_sequence_privilege('sc_operator_up1101',c.oid,'USAGE')
    ) OR EXISTS (
        SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
        WHERE n.nspname='sc' AND c.relkind='S'
          AND (has_sequence_privilege('sc_observer_up1101',c.oid,'USAGE')
            OR has_sequence_privilege('sc_observer_up1101',c.oid,'SELECT')
            OR has_sequence_privilege('sc_observer_up1101',c.oid,'UPDATE'))
    ) THEN
        RAISE EXCEPTION 'A10/A11: матрица прав на последовательности нарушена';
    END IF;
    IF EXISTS (
        SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
        WHERE n.nspname='sc' AND c.relkind IN ('r','p')
          AND (NOT has_table_privilege('sc_operator_up1101',c.oid,'SELECT')
            OR CASE WHEN c.relname IN ('orders','order_items')
                    THEN (NOT has_table_privilege('sc_operator_up1101',c.oid,'INSERT')
                       OR NOT has_table_privilege('sc_operator_up1101',c.oid,'UPDATE'))
                    ELSE (has_table_privilege('sc_operator_up1101',c.oid,'INSERT')
                       OR has_table_privilege('sc_operator_up1101',c.oid,'UPDATE'))
               END)
    ) THEN
        RAISE EXCEPTION 'A10: оператор не имеет точную матрицу SELECT/INSERT/UPDATE';
    END IF;
    IF EXISTS (
        SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
        WHERE n.nspname='sc' AND c.relkind IN ('r','p')
          AND (NOT has_table_privilege('sc_observer_up1101',c.oid,'SELECT')
            OR has_table_privilege('sc_observer_up1101',c.oid,'INSERT')
            OR has_table_privilege('sc_observer_up1101',c.oid,'UPDATE')
            OR has_table_privilege('sc_observer_up1101',c.oid,'DELETE')
            OR has_table_privilege('sc_observer_up1101',c.oid,'TRUNCATE'))
    ) THEN
        RAISE EXCEPTION 'A11: наблюдатель не имеет точную матрицу только SELECT';
    END IF;
    IF EXISTS (
        SELECT 1 FROM pg_roles
        WHERE rolname IN ('sc_operator_up1101','sc_observer_up1101')
          AND (NOT rolcanlogin OR rolsuper OR rolcreatedb OR rolcreaterole OR rolinherit
               OR rolreplication OR rolbypassrls)
    ) THEN
        RAISE EXCEPTION 'A10/A11: у прикладной роли обнаружены повышенные атрибуты';
    END IF;
    IF EXISTS (
        SELECT 1 FROM pg_auth_members m
        JOIN pg_roles member_role ON member_role.oid = m.member
        JOIN pg_roles granted_role ON granted_role.oid = m.roleid
        WHERE member_role.rolname IN ('sc_operator_up1101','sc_observer_up1101')
           OR granted_role.rolname IN ('sc_operator_up1101','sc_observer_up1101')
    ) THEN
        RAISE EXCEPTION 'A10/A11: прикладная роль входит в другую роль';
    END IF;
    IF EXISTS (
        SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
        JOIN pg_roles r ON r.oid=c.relowner
        WHERE n.nspname='sc' AND r.rolname IN ('sc_operator_up1101','sc_observer_up1101')
    ) OR EXISTS (
        SELECT 1 FROM pg_namespace n JOIN pg_roles r ON r.oid=n.nspowner
        WHERE n.nspname='sc' AND r.rolname IN ('sc_operator_up1101','sc_observer_up1101')
    ) OR EXISTS (
        SELECT 1 FROM pg_database d JOIN pg_roles r ON r.oid=d.datdba
        WHERE d.datname=current_database() AND r.rolname IN ('sc_operator_up1101','sc_observer_up1101')
    ) THEN
        RAISE EXCEPTION 'A10/A11: прикладная роль владеет объектом схемы sc';
    END IF;
    IF EXISTS (
        SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace,
             LATERAL aclexplode(COALESCE(c.relacl, acldefault('r', c.relowner))) a
        WHERE n.nspname='sc' AND a.grantee=0
          AND a.privilege_type IN ('SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER')
    ) THEN
        RAISE EXCEPTION 'A10/A11: у PUBLIC остались права на таблицы схемы sc';
    END IF;
    IF EXISTS (
        SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace,
             LATERAL aclexplode(COALESCE(c.relacl, acldefault('S', c.relowner))) a
        WHERE n.nspname='sc' AND c.relkind='S' AND a.grantee=0
          AND a.privilege_type IN ('USAGE','SELECT','UPDATE')
    ) THEN
        RAISE EXCEPTION 'A10/A11: у PUBLIC остались права на последовательности схемы sc';
    END IF;
    IF EXISTS (
        SELECT 1 FROM pg_database d,
             LATERAL aclexplode(COALESCE(d.datacl, acldefault('d', d.datdba))) a
        WHERE d.datname=current_database() AND a.grantee=0
          AND a.privilege_type IN ('CONNECT','TEMPORARY')
    ) THEN
        RAISE EXCEPTION 'A10/A11: у PUBLIC остались CONNECT/TEMPORARY на БД';
    END IF;
    IF EXISTS (
        SELECT 1 FROM pg_namespace n,
             LATERAL aclexplode(COALESCE(n.nspacl, acldefault('n', n.nspowner))) a
        WHERE (n.nspname = 'sc' AND a.grantee=0
               AND a.privilege_type IN ('USAGE','CREATE'))
           OR (n.nspname = 'public' AND a.grantee=0 AND a.privilege_type='CREATE')
    ) THEN
        RAISE EXCEPTION 'A10/A11: у PUBLIC остались опасные права на схемы sc/public';
    END IF;
    RAISE NOTICE 'A10/A11 ACL PASS: каталожные права и атрибуты соответствуют матрице';
END
$role_acl_check$;

-- Матрица фактически выданных прав (сохранить результат в evidence).
SELECT 'sc_operator_up1101' AS role_name, table_name, privilege_type
FROM information_schema.role_table_grants
WHERE grantee='sc_operator_up1101'
UNION ALL
SELECT 'sc_observer_up1101', table_name, privilege_type
FROM information_schema.role_table_grants
WHERE grantee='sc_observer_up1101'
ORDER BY role_name, table_name, privilege_type;

-- Пароли задаются отдельно интерактивно через pgAdmin/свойства роли или psql \password.
-- Никогда не записывайте пароль в SQL, README, ZIP, dump или скриншоты.

-- ======================== END sql/08_roles.sql ==========================
