require "test_helper"

class SidekiqInitializerTest < ActiveSupport::TestCase
  FakeConfig = Struct.new(:redis, :error_handlers)

  test "resolves Sidekiq Redis URL with blank-string fallback" do
    server_config, client_config = load_initializer("SIDEKIQ_REDIS_URL" => "", "REDIS_URL" => "redis://valkey:6379/0")
    assert_equal({ url: "redis://valkey:6379/0" }, server_config.redis)
    assert_equal({ url: "redis://valkey:6379/0" }, client_config.redis)

    server_config, client_config = load_initializer("SIDEKIQ_REDIS_URL" => "  ", "REDIS_URL" => "")
    assert_equal({ url: "redis://localhost:6379/0" }, server_config.redis)
    assert_equal({ url: "redis://localhost:6379/0" }, client_config.redis)

    server_config, client_config = load_initializer("SIDEKIQ_REDIS_URL" => "redis://valkey:6379/3", "REDIS_URL" => "redis://valkey:6379/0")
    assert_equal({ url: "redis://valkey:6379/3" }, server_config.redis)
    assert_equal({ url: "redis://valkey:6379/3" }, client_config.redis)
  end

  test "reports unhandled Sidekiq server errors to Rails.error" do
    server_config, = load_initializer("SIDEKIQ_REDIS_URL" => nil, "REDIS_URL" => nil)
    assert_equal 1, server_config.error_handlers.size

    error = RuntimeError.new("job failed")
    context = { context: "Job raised exception", job: { "class" => "ScheduledTaskJob" } }
    Rails.error.expects(:report).with(error, handled: false, context: context, source: "application.sidekiq").once

    server_config.error_handlers.first.call(error, context, Sidekiq::Config.new)
  end

  test "sidekiq.yml and database.sqlite.yml handle blank SIDEKIQ_CONCURRENCY and keep pool headroom" do
    [ nil, "", "   " ].each do |blank_value|
      sidekiq_config = parse_yaml("config/sidekiq.yml", "SIDEKIQ_CONCURRENCY" => blank_value)
      sqlite_config = parse_yaml("config/database.sqlite.yml", "SIDEKIQ_CONCURRENCY" => blank_value)

      assert_equal 5, sidekiq_config.fetch("concurrency")
      assert_equal 7, sqlite_config.dig("production", "primary", "pool")
    end

    assert_equal 5, parse_yaml("config/database.sqlite.yml", "SIDEKIQ_CONCURRENCY" => "1").dig("production", "primary", "pool")
    assert_equal 10, parse_yaml("config/sidekiq.yml", "SIDEKIQ_CONCURRENCY" => "10").fetch("concurrency")
    assert_equal 12, parse_yaml("config/database.sqlite.yml", "SIDEKIQ_CONCURRENCY" => "10").dig("production", "primary", "pool")
  end

  private
    def load_initializer(env_overrides)
      server_config = FakeConfig.new(nil, [])
      client_config = FakeConfig.new(nil, [])

      with_env(env_overrides) do
        with_stubbed_sidekiq_configure(server_config, client_config) do
          load Rails.root.join("config/initializers/sidekiq.rb").to_s
        end
      end

      [ server_config, client_config ]
    end

    def parse_yaml(path, env_overrides)
      with_env(env_overrides) do
        YAML.safe_load(ERB.new(Rails.root.join(path).read).result, aliases: true)
      end
    end

    def with_env(overrides)
      original = overrides.keys.index_with { |key| ENV[key] }
      overrides.each { |key, value| value.nil? ? ENV.delete(key) : ENV[key] = value }
      yield
    ensure
      original.each { |key, value| value.nil? ? ENV.delete(key) : ENV[key] = value }
    end

    def with_stubbed_sidekiq_configure(server_config, client_config)
      original_server = Sidekiq.method(:configure_server)
      original_client = Sidekiq.method(:configure_client)

      Sidekiq.define_singleton_method(:configure_server) { |&block| block.call(server_config) }
      Sidekiq.define_singleton_method(:configure_client) { |&block| block.call(client_config) }

      yield
    ensure
      Sidekiq.define_singleton_method(:configure_server, original_server)
      Sidekiq.define_singleton_method(:configure_client, original_client)
    end
end
