class ScheduledTaskJob < ApplicationJob
  TASKS = {
    "deliver_bundled_notifications" => -> { Notification::Bundle.deliver_all_later },
    "auto_postpone_all_due" => -> { Card.auto_postpone_all_due },
    "cleanup_webhook_deliveries" => -> { Webhook::Delivery.cleanup },
    "cleanup_magic_links" => -> { MagicLink.cleanup },
    "cleanup_transfers" => -> { Identity::Transfer.cleanup },
    "cleanup_oauth_retired_refresh_tokens" => -> { Oauth::RetiredRefreshToken.cleanup },
    "forget_oauth_refresh_successors" => -> { Oauth::RetiredRefreshToken.forget_successors },
    "cleanup_lapsed_oauth_grants" => -> { Identity::AccessToken.cleanup },
    "cleanup_oauth_redeemed_authorization_codes" => -> { Oauth::RedeemedAuthorizationCode.cleanup },
    "cleanup_delegated_oauth_tokens" => -> { Identity::AccessToken.cleanup_delegated },
    "cleanup_exports" => -> { Export.cleanup },
    "cleanup_imports" => -> { Account::Import.cleanup },
    "cleanup_oauth_clients" => -> { Oauth::Client.cleanup },
    "yabeda_actioncable" => -> { Yabeda::ActionCable.measure }
  }.freeze

  queue_as :backend
  sidekiq_options retry: false

  def perform(task_name)
    task = TASKS.fetch(task_name.to_s) do
      raise ArgumentError, "Unknown scheduled task: #{task_name.inspect}"
    end

    task.call
  end
end
