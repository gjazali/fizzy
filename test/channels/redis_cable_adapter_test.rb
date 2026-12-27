require "test_helper"
require "action_cable/subscription_adapter/redis"

class RedisCableAdapterTest < ActiveSupport::TestCase
  class FakeListener
    def add_subscriber(*); end
    def shutdown; end
  end

  test "subscription adapter resolves executor and subscribes against installed Action Cable" do
    adapter = ActionCable::SubscriptionAdapter::Redis.new(ActionCable.server)
    ActionCable::SubscriptionAdapter::Redis::Listener.stubs(:new).returns(FakeListener.new)

    assert_nothing_raised do
      adapter.subscribe("fizzy:redis_cable_adapter_regression", ->(_message) { })
    end
    adapter.shutdown
  end

  test "cable config uses async in development without REDIS_URL and redis in production" do
    config = parse_cable_config("REDIS_URL" => nil, "CABLE_REDIS_URL" => nil)

    assert_equal "async", config.dig("development", "adapter")
    assert_equal "test", config.dig("test", "adapter")
    assert_equal "redis", config.dig("production", "adapter")
    assert_equal "fizzy_production", config.dig("production", "channel_prefix")
  end

  test "cable config uses redis in development when REDIS_URL is set" do
    config = parse_cable_config("REDIS_URL" => "redis://valkey:6379/0", "CABLE_REDIS_URL" => nil)

    assert_equal "redis", config.dig("development", "adapter")
    assert_equal "redis://valkey:6379/0", config.dig("development", "url")
    assert_equal "fizzy_development", config.dig("development", "channel_prefix")
  end

  test "CABLE_REDIS_URL overrides REDIS_URL" do
    config = parse_cable_config("REDIS_URL" => "redis://valkey:6379/0", "CABLE_REDIS_URL" => "redis://valkey:6379/2")

    assert_equal "redis://valkey:6379/2", config.dig("production", "url")
  end

  test "blank CABLE_REDIS_URL falls back to REDIS_URL and default" do
    fallback_config = parse_cable_config("REDIS_URL" => "redis://valkey:6379/0", "CABLE_REDIS_URL" => "   ")
    assert_equal "redis", fallback_config.dig("development", "adapter")
    assert_equal "redis://valkey:6379/0", fallback_config.dig("production", "url")

    blank_config = parse_cable_config("REDIS_URL" => "", "CABLE_REDIS_URL" => "  ")
    assert_equal "async", blank_config.dig("development", "adapter")
    assert_equal "redis://localhost:6379/1", blank_config.dig("production", "url")
  end

  private
    def parse_cable_config(overrides)
      original = overrides.keys.index_with { |key| ENV[key] }
      overrides.each { |key, value| value.nil? ? ENV.delete(key) : ENV[key] = value }
      YAML.safe_load(ERB.new(Rails.root.join("config/cable.yml").read).result, aliases: true)
    ensure
      original.each { |key, value| value.nil? ? ENV.delete(key) : ENV[key] = value }
    end
end
