Bridgetown.configure do
  template_engine "liquid"
  base_path ENV.fetch("PAGES_BASE_PATH", "")
end
