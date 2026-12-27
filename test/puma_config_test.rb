require "test_helper"
require "puma/configuration"

class PumaConfigTest < ActiveSupport::TestCase
  test "puma loads tmp_restart cleanly across environments" do
    %w[ development test production ].each do |env|
      plugins = puma_plugins_for(env)

      assert_includes plugins, :tmp_restart, "#{env}: expected tmp_restart plugin"
    end
  end

  private
    KNOWN_PLUGINS = %i[ tmp_restart ]

    def puma_plugins_for(env)
      with_rails_env(env) do
        config = Puma::Configuration.new({}, config_files: [ Rails.root.join("config/puma.rb").to_s ])
        config.load

        instances = config.plugins.instance_variable_get(:@instances)
        KNOWN_PLUGINS.select { |name| instances.any? { |plugin| plugin.is_a?(Puma::Plugins.find(name)) } }
      end
    end

    def with_rails_env(env)
      original = Rails.env
      Rails.env = env
      yield
    ensure
      Rails.env = original
    end
end
