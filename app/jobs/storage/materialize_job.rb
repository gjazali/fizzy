class Storage::MaterializeJob < ApplicationJob
  include ConcurrencyLimited

  queue_as :backend
  limits_concurrency key: ->(owner) { owner }, coalesce: true

  discard_on ActiveJob::DeserializationError

  def perform(owner)
    owner.materialize_storage
  end
end
