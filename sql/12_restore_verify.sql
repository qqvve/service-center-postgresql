-- A12 | Выполнить после pg_restore, подключившись к service_center_restore_test.
DO $restore_check$
BEGIN
    IF current_database() = 'service_center' THEN
        RAISE EXCEPTION 'Нельзя проверять восстановление в оригинальной БД service_center';
    END IF;
    IF (SELECT count(*) FROM information_schema.tables
        WHERE table_schema='sc' AND table_type='BASE TABLE') <> 7 THEN
        RAISE EXCEPTION 'A12 FAILED: восстановлено не 7 таблиц';
    END IF;
    IF (SELECT count(*) FROM sc.clients) <> 220
       OR (SELECT count(*) FROM sc.devices) <> 530
       OR (SELECT count(*) FROM sc.employees) <> 5
       OR (SELECT count(*) FROM sc.services) <> 10
       OR (SELECT count(*) FROM sc.orders) <> 10050
       OR (SELECT count(*) FROM sc.order_items) <> 15100 THEN
        RAISE EXCEPTION 'A12 FAILED: количество строк после восстановления не совпало';
    END IF;
    IF (SELECT count(*) FROM pg_constraint WHERE connamespace='sc'::regnamespace AND contype='p') <> 7 THEN
        RAISE EXCEPTION 'A12 FAILED: не все PK восстановлены';
    END IF;
    IF (SELECT count(*) FROM pg_constraint WHERE connamespace='sc'::regnamespace AND contype='f') <> 6 THEN
        RAISE EXCEPTION 'A12 FAILED: не все FK восстановлены';
    END IF;
    IF (SELECT count(*) FROM pg_constraint WHERE connamespace='sc'::regnamespace AND contype='u') <> 5 THEN
        RAISE EXCEPTION 'A12 FAILED: не все UNIQUE восстановлены';
    END IF;
    IF (SELECT count(*) FROM pg_constraint WHERE connamespace='sc'::regnamespace AND contype='c') <> 14 THEN
        RAISE EXCEPTION 'A12 FAILED: не все CHECK восстановлены';
    END IF;
    IF (SELECT count(*) FROM pg_indexes WHERE schemaname='sc'
        AND indexname IN ('idx_orders_device_id','idx_orders_planned_on','idx_orders_status_received')) <> 3 THEN
        RAISE EXCEPTION 'A12 FAILED: не все дополнительные индексы восстановлены';
    END IF;
    RAISE NOTICE 'A12 PASS: структура, объёмы, PK/FK и I01-I03 восстановлены';
END
$restore_check$;

SELECT table_name FROM information_schema.tables
WHERE table_schema='sc' AND table_type='BASE TABLE'
ORDER BY table_name;
SELECT schemaname,tablename,indexname,indexdef
FROM pg_indexes WHERE schemaname='sc' ORDER BY tablename,indexname;
