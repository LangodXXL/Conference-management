# Управление конференциями

PostgreSQL хранит программу, регистрации, оплаты и бронирования. Ktor предоставляет REST API и Swagger. Flyway запускается от владельца схемы, сервер подключается как `conference_app`.

## Запуск

1. Скопируйте `.env.example` в `.env` и задайте три разных пароля. Файл `.env` исключён из Git.
2. Выполните `docker compose up --build -d`. Сервисы `migrate` и `grants` готовят базу и завершаются.
3. Откройте [Swagger UI](http://localhost:8080/swagger). Если изменили `APP_PORT`, используйте этот порт.

В Swagger создайте конференцию с будущей датой, участника и помещение. Через `POST /conferences/{id}/program` добавьте секцию и доклад, через `POST /registrations/purchase` купите билет, через `POST /sessions/{id}/bookings` забронируйте место по `registrationId`. Отмените регистрацию через `POST /registrations/{id}/cancel` и проверьте билет в `GET /tickets/{id}`. Отчёты доступны в `GET /analytics/{report}`.

## Модель данных

```mermaid
erDiagram
    CONFERENCES ||--o{ REGISTRATIONS : receives
    PARTICIPANTS ||--o{ REGISTRATIONS : makes
    REGISTRATIONS ||--o| TICKETS : has
    CONFERENCES ||--o{ SESSIONS : includes
    ROOMS ||--o{ SESSIONS : hosts
    SESSIONS ||--o{ REPORTS : includes
    PARTICIPANTS ||--o{ REPORTS : presents
    SESSIONS ||--o{ SESSION_REGISTRATIONS : reserves
    REGISTRATIONS ||--o{ SESSION_REGISTRATIONS : books
```

Атрибуты сущностей определяются их первичными ключами. Дополнительные кандидатные ключи — email участника, пара корпуса и названия помещения, пара участника и конференции в регистрации и идентификатор регистрации в билете. Ключ бронирования состоит из секции и регистрации, дополнительных атрибутов в нём нет. Сумма покупки фиксируется в билете, а базовая цена хранится у конференции. Связи с билетом защищают историю покупки, секция владеет докладами и бронированиями.

## Проверки и эксперименты

- `./gradlew test` запускает JUnit 5 и поднимает PostgreSQL 16 через Testcontainers. Нужен работающий Docker.
- Для SQL-сценариев используйте две отдельные базы с миграциями. Настройте `PGHOST`, `PGPORT`, `PGDATABASE`, `PGUSER` и `PGPASSFILE` для роли владельца.
- В первой базе выполните `psql -X -f sql/experiments/transactions.sql`, затем `psql -X -f sql/data/generate-demo.sql` и `bash sql/experiments/concurrency.sh`.
- Во второй выполните `psql -X -f sql/data/generate-performance.sql`, затем `psql -X -f sql/experiments/optimization.sql`. Сценарий сравнивает три запроса на одинаковых данных и откатывает изменения индексов. [Измерения и влияние на запись](sql/experiments/optimization-results.tsv).
- Лабораторные данные загружаются скриптом `sql/data/restore-original.sql` между запуском `./gradlew run --args=original-schema` и `./gradlew run`. Для уже существующей исходной схемы используется `./gradlew run --args=legacy`. Команды Flyway принимают `DB_URL`, `DB_USER` и `DB_PASSWORD`.
