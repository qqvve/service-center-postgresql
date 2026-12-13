-- УП 11.01 | Шаг 1/8 | Создание БД
-- Выполнить ОТДЕЛЬНО при подключении к служебной БД postgres.
-- Не запускать внутри BEGIN/COMMIT. Не удаляет существующие базы.
-- Если service_center уже существует, PostgreSQL вернёт duplicate_database (42P04).
CREATE DATABASE service_center
    WITH ENCODING = 'UTF8'
    TEMPLATE = template0;
