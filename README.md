# WebDevCourseGem Telegram Bot

Telegram-бот, реализующий функционал гема [WebDevCourseGem](https://github.com/) — DSL для построения SQL-запросов. Пользователь интерактивно (через команды или inline-кнопки) собирает цепочку операций `select → where → order → ...`, а бот возвращает готовый SQL.

## Возможности

Полное соответствие API гема:

| Гем                                | Команда бота                         |
|------------------------------------|--------------------------------------|
| `SQL.from(:users)`                 | `/from users`                        |
| `.select(:id, :name)`              | `/select id, name`                   |
| `.where(status: 'active')`         | `/where status: active`              |
| `.where_not(status: 'banned')`     | `/where_not status: banned`          |
| `.or(is_vip: true)`                | `/or is_vip: true`                   |
| `.order(:created_at, :desc)`       | `/order created_at desc`             |
| `.limit(10)`                       | `/limit 10`                          |
| `.group(:category)`                | `/group category`                    |
| `.join('users', 'a.uid = u.id')`   | `/join users ON a.uid = u.id`        |
| `.to_sql`                          | `/to_sql`                            |
| `.count`                           | `/count`                             |
| `.delete_all`                      | `/delete_all`                        |
| `.update_all(status: 'inactive')`  | `/update_all status: inactive`       |

Плюс: `/menu` (inline-кнопки), `/show`, `/undo`, `/reset`.

## Установка

```bash
# Ruby >= 3.0
bundle install
```

## Запуск

1. Получите токен у [@BotFather](https://t.me/BotFather) в Telegram.
2. Экспортируйте его:

   ```bash
   export TELEGRAM_BOT_TOKEN='123456789:AAAA-BBBB-....'
   ```

3. Запустите бот:

   ```bash
   ruby bot.rb
   ```

## Пример диалога

```
User: /from users
Bot:  ✅ Таблица: users

User: /select id, username, email
Bot:  ➕ SELECT добавлен.

User: /order created_at desc
User: /limit 5
User: /to_sql
Bot:  ✅ Готовый SQL:
      SELECT id, username, email FROM users ORDER BY created_at DESC LIMIT 5;
```

## Формат значений

Парсер автоматически определяет типы:

- `name: John` → `'John'` (строка в кавычках)
- `age: 18` → `18` (число)
- `active: true` → `true`
- `deleted_at: nil` → `nil`

Любое непустое нечисловое значение воспринимается как строка — это соответствует поведению гема (`value.is_a?(String) ? "'#{value}'" : value`).

## Структура

```
tg_bot/
├── bot.rb                  # главный файл, event-loop и обработчики
├── Gemfile
├── lib/
│   ├── web_dev_course_gem.rb   # копия исходного гема
│   ├── query_builder.rb        # менеджер состояния запроса на чат
│   └── input_parser.rb         # парсинг пользовательских строк
└── README.md
```

## Архитектурные заметки

- **Состояние** хранится в памяти процесса — `Hash[chat_id → QueryBuilder]`. Для продакшена замените на Redis/Postgres.
- **QueryBuilder** хранит не готовый `Query`-объект, а *список шагов*. Это нужно, потому что `update_all`/`delete_all` в геме сразу возвращают строку (не `Query`), и для `/undo` нам в любом случае нужна возможность пересобрать цепочку.
- **Безопасность:** бот выдаёт *только строку SQL* — он ничего не исполняет в БД. Это же и ограничение гема: он валидирует ввод минимально, в строковые значения просто оборачиваются в кавычки без экранирования. Не подставляйте сгенерированный SQL в БД без доп. проверок.
