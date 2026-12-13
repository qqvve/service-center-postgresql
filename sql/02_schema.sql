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
