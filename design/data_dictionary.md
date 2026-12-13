# Словарь данных — схема `sc`

Типы приведены для PostgreSQL. `PK` — первичный ключ, `FK` — внешний ключ, `UQ` — уникальность.

| Таблица | Поле | Тип | NULL | DEFAULT | Ключ / ограничение | Назначение |
|---|---|---|---|---|---|---|
| `order_statuses` | `status_code` | text | нет | — | PK, CHECK | Код статуса: accepted / in_progress / completed / cancelled |
| | `title` | text | нет | — | UQ | Название статуса |
| `clients` | `client_id` | integer identity | нет | identity | PK | Идентификатор клиента |
| | `full_name` | text | нет | — | CHECK непустое | ФИО |
| | `phone` | text | нет | — | UQ, CHECK непустое | Уникальный телефон |
| | `email` | text | да | — | — | Электронная почта |
| | `created_at` | timestamptz | нет | now() | — | Дата регистрации |
| `devices` | `device_id` | integer identity | нет | identity | PK | Идентификатор устройства |
| | `client_id` | integer | нет | — | FK → clients, индекс | Владелец устройства |
| | `kind` | text | нет | — | CHECK непустое | Тип техники |
| | `brand` | text | нет | — | CHECK непустое | Производитель |
| | `model` | text | нет | — | CHECK непустое | Модель |
| | `serial_no` | text | да | — | UQ | Серийный номер, если указан |
| `employees` | `employee_id` | integer identity | нет | identity | PK | Идентификатор сотрудника |
| | `full_name` | text | нет | — | CHECK непустое | ФИО |
| | `position` | text | нет | — | — | Должность |
| | `phone` | text | да | — | UQ | Телефон, если указан |
| | `is_active` | boolean | нет | true | — | Активность сотрудника |
| `services` | `service_id` | integer identity | нет | identity | PK | Идентификатор услуги |
| | `name` | text | нет | — | UQ, CHECK непустое | Наименование |
| | `price` | numeric(12,2) | нет | — | CHECK >= 0 | Текущая цена |
| | `is_active` | boolean | нет | true | — | Доступность услуги |
| `orders` | `order_id` | integer identity | нет | identity | PK | Идентификатор заказа |
| | `device_id` | integer | нет | — | FK → devices, I01 | Устройство в заказе |
| | `employee_id` | integer | нет | — | FK → employees, базовый индекс | Ответственный сотрудник |
| | `status_code` | text | нет | accepted | FK → order_statuses | Статус |
| | `received_on` | date | нет | — | — | Дата приёма |
| | `planned_on` | date | да | — | CHECK >= received_on, I02 | Плановая дата завершения |
| | `completed_on` | date | да | — | CHECK >= received_on; согласован со статусом | Фактическая дата завершения |
| | `created_at` | timestamptz | нет | now() | — | Время создания записи |
| `order_items` | `order_id` | integer | нет | — | PK (составной), FK → orders ON DELETE CASCADE | Заказ |
| | `service_id` | integer | нет | — | PK (составной), FK → services ON DELETE RESTRICT | Услуга |
| | `qty` | integer | нет | — | CHECK > 0 | Количество |
| | `price_at_order` | numeric(12,2) | нет | — | CHECK >= 0 | Историческая цена на момент оформления |

## Связи и кратности

- `clients 1:N devices` — у клиента может быть несколько устройств.
- `devices 1:N orders` — у устройства может быть несколько заказов в разные даты.
- `employees 1:N orders` — один сотрудник может отвечать за много заказов.
- `order_statuses 1:N orders` — один статус используется многими заказами.
- `orders 1:N order_items` и `services 1:N order_items`; вместе реализуют `orders M:N services`.

## Обоснование 3НФ

Справочники клиентов, устройств, сотрудников, услуг и статусов отделены от заказов. Атрибуты каждой сущности зависят от ключа этой сущности. Связь M:N вынесена в `order_items`. `price_at_order` — намеренный исторический снимок стоимости: текущая цена `services.price` может измениться, но сумма ранее оформленного заказа должна остаться прежней. Это не ошибка нормализации, а атрибут факта продажи/оказания услуги.

## Правила удаления и изменения

- `clients → devices`, `devices → orders`, `employees → orders`, `order_statuses → orders`, `services → order_items`: `ON DELETE RESTRICT` — не удалять сущности, пока на них ссылаются рабочие записи.
- `orders → order_items`: `ON DELETE CASCADE` — позиции тестового/удаляемого заказа удаляются вместе с заказом.
- FK с `ON UPDATE CASCADE` заданы для `devices.client_id`, `orders.device_id`, `orders.employee_id`; прочие ключи — стабильные коды/identity.
