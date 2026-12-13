-- УП 11.01 | A11 | Проверка наблюдателя
-- Подключиться ОТДЕЛЬНО логином sc_observer_up1101 после назначения пароля.

SELECT count(*) AS readable_orders FROM sc.orders;
SELECT count(*) AS readable_clients FROM sc.clients;

DO $observer_denied$
BEGIN
    BEGIN
        INSERT INTO sc.orders(device_id,employee_id,status_code,received_on)
        VALUES (1,1,'accepted',CURRENT_DATE);
        RAISE EXCEPTION 'A11 FAILED: наблюдателю разрешён INSERT';
    EXCEPTION WHEN insufficient_privilege THEN
        RAISE NOTICE 'A11 PASS: INSERT запрещён';
    END;
    BEGIN
        UPDATE sc.orders SET planned_on=planned_on WHERE order_id=-1;
        RAISE EXCEPTION 'A11 FAILED: наблюдателю разрешён UPDATE';
    EXCEPTION WHEN insufficient_privilege THEN
        RAISE NOTICE 'A11 PASS: UPDATE запрещён';
    END;
    BEGIN
        DELETE FROM sc.orders WHERE order_id=-1;
        RAISE EXCEPTION 'A11 FAILED: наблюдателю разрешён DELETE';
    EXCEPTION WHEN insufficient_privilege THEN
        RAISE NOTICE 'A11 PASS: DELETE запрещён';
    END;
    BEGIN
        CREATE TABLE sc.observer_forbidden_ddl(id integer);
        RAISE EXCEPTION 'A11 FAILED: наблюдателю разрешён DDL в sc';
    EXCEPTION WHEN insufficient_privilege THEN
        RAISE NOTICE 'A11 PASS: DDL запрещён';
    END;
    BEGIN
        CREATE TABLE public.observer_forbidden_ddl(id integer);
        RAISE EXCEPTION 'A11 FAILED: наблюдателю разрешён DDL в public';
    EXCEPTION WHEN insufficient_privilege THEN
        RAISE NOTICE 'A11 PASS: CREATE в public запрещён';
    END;
END
$observer_denied$;
