

module InputParser
  module_function

  def parse_fields(input)
    input.split(',').map { |f| f.strip.to_sym }.reject { |f| f.empty? || f == :"" }
  end

  def parse_conditions(input)
    result = {}
    input.split(',').each do |pair|
      key, value = pair.split(':', 2).map(&:strip)
      next if key.nil? || key.empty?

      result[key.to_sym] = coerce_value(value)
    end
    result
  end

  def parse_order(input)
    parts = input.strip.split(/\s+/)
    field = parts[0].to_sym
    direction = (parts[1] || 'asc').downcase.to_sym
    direction = :asc unless %i[asc desc].include?(direction)
    [field, direction]
  end

  def parse_limit(input)
    Integer(input.strip)
  rescue ArgumentError, TypeError
    raise ArgumentError, "LIMIT должен быть целым числом, получено: #{input.inspect}"
  end

  def parse_join(input)
    if input.include?(' ON ') || input.include?(' on ')
      parts = input.split(/ ON /i, 2)
      [parts[0].strip, parts[1].strip]
    else
      [input.strip, nil]
    end
  end

  def coerce_value(value)
    return nil if value.nil?
    stripped = value.strip
    return nil if stripped.empty? || stripped.downcase == 'nil' || stripped.downcase == 'null'
    return true  if stripped.downcase == 'true'
    return false if stripped.downcase == 'false'

    return Integer(stripped) if stripped.match?(/\A-?\d+\z/)
    return Float(stripped)   if stripped.match?(/\A-?\d+\.\d+\z/)

    stripped.gsub(/\A['"]|['"]\z/, '')
  end
end
