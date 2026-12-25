\set ON_ERROR_STOP on

BEGIN;

INSERT INTO public.conferences (id, name, description, start_date, end_date, location)
OVERRIDING SYSTEM VALUE VALUES
    (1, 'AndroidConf 2026', 'Конференция по Android-разработке', '2026-11-10', '2026-11-12', 'Москва'),
    (2, 'Conf 2026', 'Конференция по Kotlin и KMP', '2026-12-05', '2026-12-06', 'Санкт-Петербург'),
    (3, 'AI Summit 2026', 'Конференция по искусственному интеллекту', '2026-11-20', '2026-11-21', 'Казань'),
    (5, 'KotlinConf 2027', 'Конференция по Kotlin', '2027-02-10', '2027-02-12', 'Москва'),
    (6, 'CyberSec 2027', 'Конференция по кибербезопасности', '2027-03-15', '2027-03-17', 'Санкт-Петербург'),
    (7, 'Data Science 2027', 'Конференция по анализу данных', '2027-04-05', '2027-04-07', 'Москва'),
    (8, 'MobileDev 2027', 'Конференция по мобильной разработке', '2027-05-20', '2027-05-22', 'Казань'),
    (14, 'CloudTech 2027', 'Конференция по облачным технологиям', '2027-06-10', '2027-06-12', 'Москва');

ALTER TABLE public.conferences ALTER COLUMN id RESTART WITH 15;

INSERT INTO public.participants (id, first_name, last_name, email, organization)
OVERRIDING SYSTEM VALUE VALUES
    (1, 'Иван', 'Иванов', 'ivan@example.com', 'Яндекс'),
    (2, 'Пётр', 'Петров', 'petr@example.com', 'Т-Банк'),
    (3, 'Анна', 'Смирнова', 'anna@example.com', 'VK'),
    (4, 'Мария', 'Кузнецова', 'maria@example.com', 'МТС'),
    (5, 'Алексей', 'Соколов', 'alex@example.com', 'Сбер'),
    (6, 'Елена', 'Волкова', 'elena@example.com', 'МАИ'),
    (9, 'Дмитрий', 'Орлов', 'orlov@example.com', 'Яндекс'),
    (10, 'Сергей', 'Морозов', 'morozov@example.com', 'VK'),
    (11, 'Ольга', 'Соколова', 'sokolova@example.com', 'Сбер'),
    (12, 'Никита', 'Федоров', 'fedorov@example.com', 'Т-Банк'),
    (13, 'Андрей', 'Павлов', 'pavlov@example.com', 'Ozon'),
    (14, 'Ирина', 'Козлова', 'kozlova@example.com', 'МТС'),
    (15, 'Максим', 'Новиков', 'novikov@example.com', 'Яндекс'),
    (16, 'Дарья', 'Михайлова', 'mihailova@example.com', 'VK'),
    (17, 'Павел', 'Васильев', 'vasiliev@example.com', 'Сбер'),
    (18, 'Екатерина', 'Зайцева', 'zaitseva@example.com', 'Ozon'),
    (19, 'Роман', 'Белов', 'belov@example.com', 'Т-Банк'),
    (20, 'Анастасия', 'Попова', 'popova@example.com', 'МТС'),
    (21, 'Владимир', 'Егоров', 'egorov@example.com', 'Яндекс'),
    (22, 'Татьяна', 'Лебедева', 'lebedeva@example.com', NULL),
    (23, 'Кирилл', 'Громов', 'gromov@example.com', NULL);

ALTER TABLE public.participants ALTER COLUMN id RESTART WITH 24;

INSERT INTO public.rooms (id, name, building, capacity)
OVERRIDING SYSTEM VALUE VALUES
    (1, 'Актовый зал', 'Главный корпус', 300),
    (2, '301', 'Главный корпус', 80),
    (3, '302', 'Главный корпус', 60),
    (4, '301', 'Второй корпус', 100);

ALTER TABLE public.rooms ALTER COLUMN id RESTART WITH 5;

INSERT INTO public.sessions (id, conference_id, room_id, title, start_time, end_time)
OVERRIDING SYSTEM VALUE VALUES
    (1, 1, 1, 'Открытие AndroidConf', '2026-11-10 10:00:00', '2026-11-10 11:00:00'),
    (2, 1, 2, 'Архитектура Android', '2026-11-10 12:00:00', '2026-11-10 14:00:00'),
    (3, 1, 3, 'Kotlin Coroutines', '2026-11-11 10:00:00', '2026-11-11 12:00:00'),
    (4, 2, 4, 'Kotlin Multiplatform', '2026-12-05 10:00:00', '2026-12-05 12:00:00'),
    (5, 2, 1, 'Современный Kotlin', '2026-12-06 12:00:00', '2026-12-06 14:00:00'),
    (6, 3, 2, 'Нейронные сети', '2026-11-20 11:00:00', '2026-11-20 13:00:00'),
    (7, 5, 1, 'Современный Kotlin', '2027-02-10 10:00:00', '2027-02-10 12:00:00'),
    (8, 6, 2, 'Безопасность приложений', '2027-03-15 11:00:00', '2027-03-15 13:00:00'),
    (9, 7, 3, 'Машинное обучение', '2027-04-05 10:00:00', '2027-04-05 12:00:00'),
    (10, 8, 4, 'Разработка мобильных приложений', '2027-05-20 14:00:00', '2027-05-20 16:00:00');

ALTER TABLE public.sessions ALTER COLUMN id RESTART WITH 11;

INSERT INTO public.reports (id, session_id, speaker_id, title, description, duration_minutes)
OVERRIDING SYSTEM VALUE VALUES
    (2, 2, 2, 'MVVM и MVI', 'Сравнение архитектурных подходов', 40),
    (3, 3, 3, 'Structured Concurrency', 'Работа с корутинами Kotlin', 50),
    (4, 4, 1, 'Compose Multiplatform', 'Кроссплатформенная разработка интерфейсов', 45),
    (5, 4, 6, 'KMP в реальных проектах', 'Опыт разработки KMP-приложений', 40),
    (6, 5, 5, 'Kotlin Flow', 'Реактивные потоки данных', 50),
    (7, 6, 3, 'Машинное обучение', 'Практическое применение нейронных сетей', 45),
    (1, 2, 1, 'Clean Architecture в Android', 'Проектирование многомодульных приложений', 115);

ALTER TABLE public.reports ALTER COLUMN id RESTART WITH 8;

INSERT INTO public.registrations (id, participant_id, conference_id, status)
OVERRIDING SYSTEM VALUE VALUES
    (5, 5, 2, 'registered'),
    (6, 6, 2, 'registered'),
    (7, 1, 2, 'registered'),
    (8, 3, 3, 'registered'),
    (9, 5, 3, 'cancelled'),
    (32, 9, 1, 'attended'),
    (33, 10, 1, 'attended'),
    (34, 11, 1, 'attended'),
    (35, 12, 1, 'cancelled'),
    (36, 13, 2, 'registered'),
    (37, 14, 2, 'registered'),
    (38, 15, 2, 'cancelled'),
    (39, 16, 3, 'attended'),
    (40, 17, 3, 'attended'),
    (41, 18, 3, 'registered'),
    (42, 19, 5, 'registered'),
    (43, 20, 5, 'registered'),
    (44, 21, 5, 'cancelled'),
    (45, 22, 6, 'registered'),
    (46, 23, 6, 'registered'),
    (47, 9, 7, 'registered'),
    (48, 10, 7, 'registered'),
    (49, 11, 7, 'cancelled'),
    (50, 12, 8, 'registered'),
    (51, 13, 8, 'registered'),
    (52, 14, 8, 'registered'),
    (1, 1, 1, 'attended'),
    (2, 2, 1, 'attended'),
    (3, 3, 1, 'attended'),
    (4, 4, 1, 'attended');

ALTER TABLE public.registrations ALTER COLUMN id RESTART WITH 53;

INSERT INTO public.tickets (id, paid_price, date, paid_type, participant_id, conference_id)
OVERRIDING SYSTEM VALUE VALUES
    (1, 1000.00, '2026-08-05 00:00:00', 'online', 1, 1),
    (2, 1200.00, '2026-08-10 00:00:00', 'offline', 2, 1),
    (3, 1000.00, '2026-08-15 00:00:00', 'online', 3, 1),
    (4, 1500.00, '2026-08-20 00:00:00', 'online', 4, 1),
    (5, 1200.00, '2026-08-25 00:00:00', 'offline', 9, 1),
    (6, 1000.00, '2026-09-01 00:00:00', 'online', 10, 1),
    (7, 1500.00, '2026-09-05 00:00:00', 'online', 11, 1),
    (8, 1000.00, '2026-09-10 00:00:00', 'offline', 1, 2),
    (9, 1100.00, '2026-09-15 00:00:00', 'online', 5, 2),
    (10, 1300.00, '2026-09-20 00:00:00', 'online', 6, 2),
    (11, 1000.00, '2026-09-25 00:00:00', 'offline', 13, 2),
    (12, 1500.00, '2026-10-01 00:00:00', 'online', 14, 2),
    (13, 1200.00, '2026-10-05 00:00:00', 'online', 3, 3),
    (14, 1400.00, '2026-10-10 00:00:00', 'offline', 5, 3),
    (15, 1600.00, '2026-10-15 00:00:00', 'online', 16, 3),
    (16, 1200.00, '2026-10-20 00:00:00', 'online', 17, 3),
    (17, 1500.00, '2026-10-25 00:00:00', 'offline', 18, 3),
    (18, 2000.00, '2026-11-01 00:00:00', 'online', 19, 5),
    (19, 1800.00, '2026-11-05 00:00:00', 'online', 20, 5),
    (20, 2200.00, '2026-11-10 00:00:00', 'offline', 21, 5),
    (21, 2000.00, '2026-11-15 00:00:00', 'online', 22, 6),
    (22, 1800.00, '2026-11-20 00:00:00', 'offline', 23, 6),
    (23, 2500.00, '2026-12-01 00:00:00', 'online', 9, 6),
    (24, 2200.00, '2026-12-05 00:00:00', 'online', 10, 7),
    (25, 2000.00, '2026-12-10 00:00:00', 'offline', 11, 7),
    (26, 2500.00, '2026-12-15 00:00:00', 'online', 12, 7),
    (27, 1800.00, '2027-01-05 00:00:00', 'online', 13, 7),
    (28, 2000.00, '2027-01-10 00:00:00', 'offline', 14, 8),
    (29, 2300.00, '2027-01-15 00:00:00', 'online', 15, 8),
    (30, 2500.00, '2027-01-20 00:00:00', 'online', 16, 8);

ALTER TABLE public.tickets ALTER COLUMN id RESTART WITH 31;

REFRESH MATERIALIZED VIEW public.conference_statistics;

COMMIT;
