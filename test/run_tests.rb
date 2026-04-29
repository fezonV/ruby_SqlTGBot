Dir.children(__dir__).grep(/_test\.rb\z/).sort.each do |file|
  require_relative file
end
