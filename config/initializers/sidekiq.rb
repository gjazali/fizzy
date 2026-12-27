redis_url = ENV["SIDEKIQ_REDIS_URL"].presence || ENV["REDIS_URL"].presence || "redis://localhost:6379/0"

Sidekiq.configure_server do |config|
  config.redis = { url: redis_url }
  config.error_handlers << ->(exception, context, _config = nil) do
    Rails.error.report(exception, handled: false, context: context, source: "application.sidekiq")
  end
end

Sidekiq.configure_client do |config|
  config.redis = { url: redis_url }
end

Sidekiq::Cron.configure do |config|
  config.enabled = Rails.env.production?
  config.cron_schedule_file = "config/schedule.yml"
end
