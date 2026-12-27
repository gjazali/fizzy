class Storage::ReconcileJob < ApplicationJob
  include ConcurrencyLimited

  class ReconcileAborted < StandardError; end

  queue_as :backend
  sidekiq_options retry: false
  limits_concurrency key: ->(owner) { owner }, coalesce: true

  discard_on ActiveJob::DeserializationError

  retry_on ReconcileAborted, wait: 1.minute, attempts: 3

  def perform(owner)
    raise ReconcileAborted, "Could not get stable snapshot for #{owner.class}##{owner.id}" unless owner.reconcile_storage
  end
end
