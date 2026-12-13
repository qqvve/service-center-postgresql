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
