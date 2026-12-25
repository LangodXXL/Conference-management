# Управление конференциями

PostgreSQL хранит программу, регистрации, оплаты и бронирования. Ktor предоставляет REST API и Swagger. Flyway запускается от владельца схемы, сервер подключается как `conference_app`.

## Запуск

1. Скопируйте `.env.example` в `.env` и задайте три разных пароля. Файл `.env` исключён из Git.
2. Выполните `docker compose up --build -d`. Сервисы `migrate` и `grants` готовят базу и завершаются.
3. Откройте [Swagger UI](http://localhost:8080/swagger). Если изменили `APP_PORT`, используйте этот порт.

В Swagger создайте конференцию с будущей датой, участника и помещение. Создайте секцию и доклад через `POST /sessions` и `POST /reports`. Через `POST /registrations/purchase` купите билет, через `POST /sessions/{id}/bookings` забронируйте место по `registrationId`. Отмените регистрацию через `POST /registrations/{id}/cancel` и проверьте билет в `GET /tickets/{id}`. Отчёты доступны в `GET /analytics/{report}`.

### Учебные данные

После запуска выполните команду от владельца схемы. Генератор создаёт учебные записи и обновляет `conference_statistics`. В Swagger представление также обновляется через `POST /analytics/conference-statistics/refresh`.

```sh
docker compose exec -T db sh -c 'PGPASSWORD="$DB_PASSWORD" psql -X -h localhost -U conference_migrator -d conferences' < sql/data/generate.sql
```

Для пакетной загрузки подготовьте CSV с заголовком `participant_id,conference_id,status`. При ошибке целиком откатывается весь пакет.

```sh
psql -X -f sql/data/load-registrations.sql < registrations.csv
```

## Проверки и эксперименты

- `./gradlew test` запускает JUnit 5 и поднимает PostgreSQL 16 через Testcontainers. Нужен работающий Docker.
- Для SQL-сценариев используйте две отдельные базы с миграциями. Настройте `PGHOST`, `PGPORT`, `PGDATABASE`, `PGUSER` и `PGPASSFILE` для роли владельца.
- В первой базе выполните `psql -X -f sql/data/generate.sql` и `psql -X -f sql/experiments/transactions.sql`. Затем откройте два подключения для эксперимента ниже.
- Во второй выполните `psql -X -v performance=1 -f sql/data/generate.sql`, затем `psql -X -f sql/experiments/optimization.sql`. Сценарий сравнивает три запроса на одинаковых данных и откатывает изменения индексов. [Измерения и влияние на запись](sql/experiments/optimization-results.tsv).
- Лабораторные данные загружаются скриптом `sql/data/restore-original.sql` между запуском `./gradlew run --args=original-schema` и `./gradlew run`. Для уже существующей исходной схемы используется `./gradlew run --args=legacy`. Команды Flyway принимают `DB_URL`, `DB_USER` и `DB_PASSWORD`.

### Конкурентное бронирование

Триггер бронирования блокирует строки регистрации и секции обновлениями без изменения значений. Блокировка регистрации согласует бронь с отменой, а блокировка секции позволяет проверить свободное место после завершения конкурирующей транзакции. В `REPEATABLE READ` PostgreSQL отклоняет запись со старым снимком с кодом `40001`. Роль приложения вызывает функции покупки, бронирования и отмены, а к таблицам билетов и бронирований имеет доступ на чтение.

Откройте два независимых подключения A и B к одной учебной базе через psql или DBeaver с автоматическим подтверждением команд вне `BEGIN`. В A создайте таблицу для моделирования одного свободного места.

```sql
CREATE TABLE experiment_bookings (registration_id bigint PRIMARY KEY);
```

В обоих подключениях выполните первые две команды до вставок. Оба увидят ноль броней.

```sql
BEGIN;
SELECT count(*) FROM experiment_bookings;
```

В A выполните `INSERT INTO experiment_bookings VALUES (1); COMMIT;`. В B выполните `INSERT INTO experiment_bookings VALUES (2); COMMIT;`. В A подтвердите аномалию командой `SELECT count(*) FROM experiment_bookings;`. Результат — две брони. Удалите экспериментальную таблицу командой `DROP TABLE experiment_bookings;`.

Для проверки защиты найдите идентификаторы секции и двух регистраций.

```sql
SELECT p.email, a.session_id, r.id AS registration_id
FROM participants p
JOIN registrations r ON r.participant_id = p.id
JOIN session_availability a ON a.conference_id = r.conference_id
WHERE a.available_seats = 1
  AND p.email IN ('demo-1-81@example.test', 'demo-1-82@example.test');
```

В A выполните `BEGIN;` и `SELECT * FROM book_session(<session_id>, <id для 81>);`, подставив числа. В B выполните `BEGIN;` и тот же вызов с идентификатором участника 82. Пока A держит транзакцию, вызов в B ждёт. В A выполните `COMMIT;`. B получит ошибку `23514` о заполненной секции. В B выполните `ROLLBACK;`.

В любом подключении выполните `SELECT capacity, booking_count, available_seats FROM session_availability WHERE session_id = <session_id>;`. Результат — `41, 41, 0`. Чтобы повторить эксперимент, удалите бронь участника 81 в этой учебной базе от владельца схемы.
