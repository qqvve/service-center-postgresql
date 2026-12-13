-- УП 11.01 | A10 | Проверка оператора
-- Подключиться ОТДЕЛЬНО логином sc_operator_up1101 после назначения пароля.
-- Успешные INSERT/UPDATE выполняются внутри транзакции и откатываются.

BEGIN;
DO $operator_allowed$
DECLARE v_order_id integer;
BEGIN
    INSERT INTO sc.orders(device_id,employee_id,status_code,received_on,planned_on)
    VALUES (1,1,'accepted',CURRENT_DATE,CURRENT_DATE+2)
    RETURNING order_id INTO v_order_id;
    INSERT INTO sc.order_items(order_id,service_id,qty,price_at_order)
    VALUES (v_order_id,1,1,1500.00);
    UPDATE sc.orders SET planned_on = planned_on + 1 WHERE order_id=v_order_id;
    UPDATE sc.order_items SET qty = qty + 1 WHERE order_id=v_order_id;
    RAISE NOTICE 'A10 PASS: оператор выполнил INSERT/UPDATE заказов и позиций';
END
$operator_allowed$;
ROLLBACK;

-- Каждый запрещённый доступ обязан вызвать insufficient_privilege.
DO $operator_denied$
BEGIN
    BEGIN
        DELETE FROM sc.orders WHERE order_id = -1;
        RAISE EXCEPTION 'A10 FAILED: оператору разрешён DELETE';
    EXCEPTION WHEN insufficient_privilege THEN
        RAISE NOTICE 'A10 PASS: DELETE запрещён';
    END;
    BEGIN
        UPDATE sc.clients SET full_name=full_name WHERE client_id=-1;
        RAISE EXCEPTION 'A10 FAILED: оператору разрешено менять справочник clients';
    EXCEPTION WHEN insufficient_privilege THEN
        RAISE NOTICE 'A10 PASS: UPDATE справочника запрещён';
    END;
    BEGIN
        CREATE TABLE sc.operator_forbidden_ddl(id integer);
        RAISE EXCEPTION 'A10 FAILED: оператору разрешён DDL в sc';
    EXCEPTION WHEN insufficient_privilege THEN
        RAISE NOTICE 'A10 PASS: DDL запрещён';
    END;
    BEGIN
        CREATE TABLE public.operator_forbidden_ddl(id integer);
        RAISE EXCEPTION 'A10 FAILED: оператору разрешён DDL в public';
    EXCEPTION WHEN insufficient_privilege THEN
        RAISE NOTICE 'A10 PASS: CREATE в public запрещён';
    END;
END
$operator_denied$;

-- После выполнения отключитесь; незакоммиченные разрешённые изменения не сохраняются.
