-- УП 11.01 | Негативные проверки A03-A04 (ОТДЕЛЬНО от развёртывания)
-- Выполнять под владельцем БД после 03_seed.sql. Каждый ожидаемый отказ изолирован
-- вложенным блоком PL/pgSQL; тестовые данные не остаются в БД.

DO $negative_constraint_tests$
BEGIN
    -- A03: FK отклоняет несуществующего клиента.
    BEGIN
        INSERT INTO sc.devices(client_id,kind,brand,model,serial_no)
        VALUES (-999999,'test','test','test','NEGATIVE-FK-1101');
        RAISE EXCEPTION 'A03 FAILED: FK пропустил несуществующий client_id';
    EXCEPTION WHEN foreign_key_violation THEN
        RAISE NOTICE 'A03 PASS: FK отклонил несуществующий client_id';
    END;

    -- A04: UNIQUE отклоняет дублирующий телефон.
    BEGIN
        INSERT INTO sc.clients(full_name,phone)
        VALUES ('Тест дубликата','+79000000001');
        RAISE EXCEPTION 'A04 FAILED: UNIQUE пропустил дубликат телефона';
    EXCEPTION WHEN unique_violation THEN
        RAISE NOTICE 'A04 PASS: UNIQUE отклонил дубликат телефона';
    END;

    -- A04: CHECK qty > 0.
    BEGIN
        INSERT INTO sc.order_items(order_id,service_id,qty,price_at_order)
        VALUES (1,4,0,100);
        RAISE EXCEPTION 'A04 FAILED: CHECK пропустил qty=0';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'A04 PASS: CHECK отклонил qty=0';
    END;

    -- A04: NOT NULL обязательного имени.
    BEGIN
        INSERT INTO sc.clients(full_name,phone)
        VALUES (NULL,'+79990000000');
        RAISE EXCEPTION 'A04 FAILED: NOT NULL пропустил NULL full_name';
    EXCEPTION WHEN not_null_violation THEN
        RAISE NOTICE 'A04 PASS: NOT NULL отклонил NULL full_name';
    END;

    -- A04: завершённый заказ обязан иметь completed_on.
    BEGIN
        INSERT INTO sc.orders(device_id,employee_id,status_code,received_on)
        VALUES (1,1,'completed',CURRENT_DATE);
        RAISE EXCEPTION 'A04 FAILED: CHECK пропустил completed без completed_on';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'A04 PASS: CHECK отклонил completed без completed_on';
    END;
END
$negative_constraint_tests$;
