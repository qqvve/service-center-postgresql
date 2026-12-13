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
