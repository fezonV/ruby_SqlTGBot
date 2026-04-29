

require 'telegram/bot'
require_relative 'lib/query_builder'
require_relative 'lib/input_parser'

env_file = File.join(__dir__, '.env')
if File.exist?(env_file)
  File.readlines(env_file, chomp: true).each do |line|
    key, value = line.split('=', 2)
    ENV[key] ||= value if key && value
  end
end

TOKEN = ENV.fetch('TELEGRAM_BOT_TOKEN') do
  abort "❌ Установите переменную окружения TELEGRAM_BOT_TOKEN\n" \
        "   export TELEGRAM_BOT_TOKEN='8636370810:AAGnxuCI-4L1K9NDFcyeL64D7HDcyI26r3M'"
end

SESSIONS = Hash.new { |h, k| h[k] = QueryBuilder.new }

WELCOME = <<~MD
  👋 *WebDevCourseGem Bot*

  Я помогу интерактивно собрать SQL-запрос с помощью гема *WebDevCourseGem*.

  *Начало:* /from `<таблица>` — например `/from users`
  *Справка:* /help
  *Меню операций:* /menu
  *Текущий запрос:* /show
  *Сбросить:* /reset
MD

HELP = <<~MD
  📖 *Команды*

  *Базовые:*
  `/from <table>` — установить таблицу (обязательно первым)
  `/show` — показать текущее состояние запроса
  `/reset` — сбросить и начать заново
  `/menu` — меню операций с кнопками
  `/undo` — отменить последний шаг

  *Операции построения (цепочка):*
  `/select id, name, email`
  `/where status: active, age: 18`
  `/where_not status: banned`
  `/or is_vip: true, is_admin: true`
  `/order created_at desc`
  `/limit 10`
  `/group category`
  `/join users ON articles.author_id = users.id`

  *Терминальные (выдают готовый SQL):*
  `/to_sql` — SELECT-запрос
  `/count` — SELECT COUNT(\\*)
  `/delete_all` — DELETE
  `/update_all field: value, ...` — UPDATE

  💡 *Форматы значений:*
  • Строки: `name: John` → `'John'`
  • Числа: `age: 18` → `18`
  • Булевы: `active: true`
  • NULL: `deleted_at: nil`
MD

def main_menu_markup
  kb = [
    [
      Telegram::Bot::Types::InlineKeyboardButton.new(text: 'SELECT',    callback_data: 'op:select'),
      Telegram::Bot::Types::InlineKeyboardButton.new(text: 'WHERE',     callback_data: 'op:where'),
      Telegram::Bot::Types::InlineKeyboardButton.new(text: 'WHERE NOT', callback_data: 'op:where_not')
    ],
    [
      Telegram::Bot::Types::InlineKeyboardButton.new(text: 'OR',        callback_data: 'op:or'),
      Telegram::Bot::Types::InlineKeyboardButton.new(text: 'ORDER',     callback_data: 'op:order'),
      Telegram::Bot::Types::InlineKeyboardButton.new(text: 'LIMIT',     callback_data: 'op:limit')
    ],
    [
      Telegram::Bot::Types::InlineKeyboardButton.new(text: 'GROUP',     callback_data: 'op:group'),
      Telegram::Bot::Types::InlineKeyboardButton.new(text: 'JOIN',      callback_data: 'op:join')
    ],
    [
      Telegram::Bot::Types::InlineKeyboardButton.new(text: '✅ TO SQL',    callback_data: 'op:to_sql'),
      Telegram::Bot::Types::InlineKeyboardButton.new(text: '🔢 COUNT',     callback_data: 'op:count')
    ],
    [
      Telegram::Bot::Types::InlineKeyboardButton.new(text: '✏️ UPDATE ALL', callback_data: 'op:update_all'),
      Telegram::Bot::Types::InlineKeyboardButton.new(text: '🗑 DELETE ALL', callback_data: 'op:delete_all')
    ],
    [
      Telegram::Bot::Types::InlineKeyboardButton.new(text: '↩️ Undo',      callback_data: 'op:undo'),
      Telegram::Bot::Types::InlineKeyboardButton.new(text: '🔄 Reset',     callback_data: 'op:reset'),
      Telegram::Bot::Types::InlineKeyboardButton.new(text: '👁 Show',      callback_data: 'op:show')
    ]
  ]
  Telegram::Bot::Types::InlineKeyboardMarkup.new(inline_keyboard: kb)
end

def send_md(bot, chat_id, text, markup: nil)
  bot.api.send_message(
    chat_id: chat_id,
    text: text,
    parse_mode: 'Markdown',
    reply_markup: markup
  )
rescue Telegram::Bot::Exceptions::ResponseError => e

  bot.api.send_message(chat_id: chat_id, text: text, reply_markup: markup)
  warn "Markdown send failed: #{e.message}"
end

def send_sql(bot, chat_id, sql)
  send_md(bot, chat_id, "✅ *Готовый SQL:*\n```sql\n#{sql}\n```")
end

def ensure_table!(builder)
  raise "Сначала задайте таблицу: /from <название>" if builder.empty?
end

AWAITING_PROMPTS = {
  select:      "Введите поля через запятую, например:\n`id, name, email`",
  where:       "Введите условия в формате `key: value`, через запятую:\n`status: active, age: 18`",
  where_not:   "Введите условия WHERE NOT:\n`status: banned`",
  or:          "Введите условия OR:\n`is_vip: true, is_admin: true`",
  order:       "Введите поле и направление:\n`created_at desc` (или просто `name`)",
  limit:       "Введите число:\n`10`",
  group:       "Введите поля через запятую:\n`category, status`",
  join:        "Введите таблицу и условие:\n`users ON articles.author_id = users.id`",
  update_all:  "Введите обновления:\n`status: inactive, bonus_points: 0`"
}.freeze

def apply_pending_input(builder, op, input)
  case op
  when :select     then builder.add_step(:select,    *InputParser.parse_fields(input))
  when :where      then builder.add_step(:where,     InputParser.parse_conditions(input))
  when :where_not  then builder.add_step(:where_not, InputParser.parse_conditions(input))
  when :or         then builder.add_step(:or,        InputParser.parse_conditions(input))
  when :order
    field, dir = InputParser.parse_order(input)
    builder.add_step(:order, field, dir)
  when :limit      then builder.add_step(:limit, InputParser.parse_limit(input))
  when :group      then builder.add_step(:group, *InputParser.parse_fields(input))
  when :join
    table, on = InputParser.parse_join(input)
    builder.add_step(:join, table, on)
  when :update_all

    return [:render, :update_all, [InputParser.parse_conditions(input)]]
  end
  [:added]
end

puts "🚀 Бот запущен. Ctrl+C для остановки."

Telegram::Bot::Client.run(TOKEN) do |bot|
  bot.listen do |message|
    case message

    when Telegram::Bot::Types::Message
      next unless message.text

      chat_id = message.chat.id
      text = message.text.strip
      builder = SESSIONS[chat_id]

      begin

        if builder.awaiting? && !text.start_with?('/')
          op = builder.pending[:op]
          builder.clear_pending
          result = apply_pending_input(builder, op, text)

          if result[0] == :render
            sql = builder.render(result[1], result[2])
            send_sql(bot, chat_id, sql)
          else
            send_md(bot, chat_id,
                    "➕ Шаг `#{op}` добавлен.\n\n#{builder.describe}",
                    markup: main_menu_markup)
          end
          next
        end

        command, args = text.split(' ', 2)
        args = args.to_s.strip

        case command
        when '/start'
          send_md(bot, chat_id, WELCOME)

        when '/help'
          send_md(bot, chat_id, HELP)

        when '/menu'
          send_md(bot, chat_id, "🛠 *Меню операций*\n\n#{builder.describe}",
                  markup: main_menu_markup)

        when '/from'
          if args.empty?
            send_md(bot, chat_id, "❗ Укажите таблицу: `/from users`")
          else
            builder.reset!
            builder.set_table(args)
            send_md(bot, chat_id,
                    "✅ Таблица: *#{args}*\n\nТеперь добавляйте операции через /menu или командами.",
                    markup: main_menu_markup)
          end

        when '/reset'
          builder.reset!
          send_md(bot, chat_id, "🔄 Запрос сброшен. Начните с `/from <table>`.")

        when '/show'
          send_md(bot, chat_id, builder.describe, markup: main_menu_markup)

        when '/undo'
          ensure_table!(builder)
          removed = builder.pop_step
          if removed
            send_md(bot, chat_id, "↩️ Отменён шаг `#{removed[0]}`.\n\n#{builder.describe}",
                    markup: main_menu_markup)
          else
            send_md(bot, chat_id, "Нечего отменять.")
          end

        when '/select'
          ensure_table!(builder)
          builder.add_step(:select, *InputParser.parse_fields(args))
          send_md(bot, chat_id, "➕ SELECT добавлен.\n\n#{builder.describe}", markup: main_menu_markup)

        when '/where'
          ensure_table!(builder)
          builder.add_step(:where, InputParser.parse_conditions(args))
          send_md(bot, chat_id, "➕ WHERE добавлен.\n\n#{builder.describe}", markup: main_menu_markup)

        when '/where_not'
          ensure_table!(builder)
          builder.add_step(:where_not, InputParser.parse_conditions(args))
          send_md(bot, chat_id, "➕ WHERE NOT добавлен.\n\n#{builder.describe}", markup: main_menu_markup)

        when '/or'
          ensure_table!(builder)
          builder.add_step(:or, InputParser.parse_conditions(args))
          send_md(bot, chat_id, "➕ OR добавлен.\n\n#{builder.describe}", markup: main_menu_markup)

        when '/order'
          ensure_table!(builder)
          field, dir = InputParser.parse_order(args)
          builder.add_step(:order, field, dir)
          send_md(bot, chat_id, "➕ ORDER добавлен.\n\n#{builder.describe}", markup: main_menu_markup)

        when '/limit'
          ensure_table!(builder)
          builder.add_step(:limit, InputParser.parse_limit(args))
          send_md(bot, chat_id, "➕ LIMIT добавлен.\n\n#{builder.describe}", markup: main_menu_markup)

        when '/group'
          ensure_table!(builder)
          builder.add_step(:group, *InputParser.parse_fields(args))
          send_md(bot, chat_id, "➕ GROUP BY добавлен.\n\n#{builder.describe}", markup: main_menu_markup)

        when '/join'
          ensure_table!(builder)
          t, on = InputParser.parse_join(args)
          builder.add_step(:join, t, on)
          send_md(bot, chat_id, "➕ JOIN добавлен.\n\n#{builder.describe}", markup: main_menu_markup)

        when '/to_sql'
          ensure_table!(builder)
          send_sql(bot, chat_id, builder.render(:to_sql))

        when '/count'
          ensure_table!(builder)
          send_sql(bot, chat_id, builder.render(:count))

        when '/delete_all'
          ensure_table!(builder)
          send_sql(bot, chat_id, builder.render(:delete_all))

        when '/update_all'
          ensure_table!(builder)
          if args.empty?
            send_md(bot, chat_id, "❗ Укажите обновления: `/update_all status: inactive`")
          else
            updates = InputParser.parse_conditions(args)
            send_sql(bot, chat_id, builder.render(:update_all, [updates]))
          end

        else
          send_md(bot, chat_id,
                  "❓ Неизвестная команда. /help для списка команд.")
        end

      rescue RuntimeError, ArgumentError => e
        send_md(bot, chat_id, "⚠️ *Ошибка:* #{e.message}")
      rescue StandardError => e
        send_md(bot, chat_id, "💥 Внутренняя ошибка: `#{e.class}: #{e.message}`")
        warn e.full_message
      end

    when Telegram::Bot::Types::CallbackQuery
      chat_id = message.message.chat.id
      builder = SESSIONS[chat_id]
      data = message.data

      bot.api.answer_callback_query(callback_query_id: message.id)

      begin
        _, op_str = data.split(':', 2)
        op = op_str.to_sym

        case op
        when :reset
          builder.reset!
          send_md(bot, chat_id, "🔄 Запрос сброшен.")

        when :undo
          ensure_table!(builder)
          removed = builder.pop_step
          msg = removed ? "↩️ Отменён `#{removed[0]}`.\n\n#{builder.describe}" : "Нечего отменять."
          send_md(bot, chat_id, msg, markup: main_menu_markup)

        when :show
          send_md(bot, chat_id, builder.describe, markup: main_menu_markup)

        when :to_sql, :count, :delete_all
          ensure_table!(builder)
          send_sql(bot, chat_id, builder.render(op))

        when :update_all, :select, :where, :where_not, :or, :order, :limit, :group, :join
          ensure_table!(builder)
          builder.await(op, AWAITING_PROMPTS[op])
          send_md(bot, chat_id, "✍️ #{AWAITING_PROMPTS[op]}")

        else
          send_md(bot, chat_id, "Неизвестная операция: #{op}")
        end

      rescue RuntimeError, ArgumentError => e
        send_md(bot, chat_id, "⚠️ *Ошибка:* #{e.message}")
      rescue StandardError => e
        send_md(bot, chat_id, "💥 Внутренняя ошибка: `#{e.class}: #{e.message}`")
        warn e.full_message
      end
    end
  end
end
