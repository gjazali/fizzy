module ConcurrencyLimited
  extend ActiveSupport::Concern

  # Acquires the lock and clears any coalesced retry marker atomically.
  ACQUIRE_SCRIPT = <<~LUA.freeze
    if redis.call("set", KEYS[1], ARGV[1], "NX", "EX", ARGV[2]) then
      redis.call("del", KEYS[2])
      return 1
    else
      return 0
    end
  LUA

  # Claims the pending retry slot so only one waiting job reschedules at a time.
  CLAIM_PENDING_SCRIPT = <<~LUA.freeze
    local current = redis.call("get", KEYS[1])
    if not current or current == ARGV[1] then
      redis.call("set", KEYS[1], ARGV[1], "EX", ARGV[2])
      return 1
    else
      return 0
    end
  LUA

  # Releases a key only when the caller still owns the token.
  RELEASE_SCRIPT = <<~LUA.freeze
    if redis.call("get", KEYS[1]) == ARGV[1] then
      return redis.call("del", KEYS[1])
    else
      return 0
    end
  LUA

  RETRY_JITTER = 0.5
  PENDING_TTL_BUFFER = 30.seconds

  included do
    class_attribute :concurrency_key, instance_accessor: false
    class_attribute :concurrency_duration, instance_accessor: false, default: 5.minutes
    class_attribute :concurrency_retry_wait, instance_accessor: false, default: 5.seconds
    class_attribute :concurrency_coalesce, instance_accessor: false, default: false

    around_perform :with_concurrency_lock
  end

  class_methods do
    def limits_concurrency(key:, duration: 5.minutes, retry_wait: 5.seconds, coalesce: false)
      self.concurrency_key = key
      self.concurrency_duration = duration
      self.concurrency_retry_wait = retry_wait
      self.concurrency_coalesce = coalesce
    end
  end

  private
    def with_concurrency_lock
      return yield unless enforce_concurrency_limit?

      lock_key = concurrency_lock_key
      token = SecureRandom.uuid

      if acquire_concurrency_lock(lock_key, token)
        begin
          yield
        ensure
          release_concurrency_lock(lock_key, token)
        end
      else
        reschedule_locked_job(lock_key)
      end
    end

    def enforce_concurrency_limit?
      self.class.concurrency_key.present? && sidekiq_adapter?
    end

    def sidekiq_adapter?
      defined?(ActiveJob::QueueAdapters::SidekiqAdapter) &&
        self.class.queue_adapter.is_a?(ActiveJob::QueueAdapters::SidekiqAdapter)
    end

    def concurrency_lock_key
      raw_key = instance_exec(*arguments, &self.class.concurrency_key)
      normalized = raw_key.respond_to?(:to_global_id) ? raw_key.to_global_id.to_s : raw_key.to_s
      "fizzy:#{Rails.env}:concurrency:#{self.class.name}:#{normalized}"
    end

    def acquire_concurrency_lock(lock_key, token)
      ttl = [ self.class.concurrency_duration.to_i, 1 ].max

      Sidekiq.redis do |conn|
        if self.class.concurrency_coalesce
          conn.call("EVAL", ACQUIRE_SCRIPT, 2, lock_key, pending_retry_key(lock_key), token, ttl) == 1
        else
          conn.call("SET", lock_key, token, "NX", "EX", ttl) == "OK"
        end
      end
    end

    def release_concurrency_lock(lock_key, token)
      Sidekiq.redis do |conn|
        conn.call("EVAL", RELEASE_SCRIPT, 1, lock_key, token)
      end
    rescue RedisClient::Error => error
      Rails.error.report(error, context: { job_class: self.class.name, lock_key: lock_key })
    end

    def reschedule_locked_job(lock_key)
      wait = jittered_retry_wait

      if self.class.concurrency_coalesce
        pending_key = pending_retry_key(lock_key)

        if claim_pending_retry(pending_key, wait)
          begin
            retry_job wait: wait
          rescue StandardError
            release_concurrency_lock(pending_key, job_id)
            raise
          end
        end
      else
        retry_job wait: wait
      end
    end

    def jittered_retry_wait
      base = self.class.concurrency_retry_wait.to_f
      base + (Kernel.rand * base * RETRY_JITTER)
    end

    def pending_retry_key(lock_key)
      "#{lock_key}:pending"
    end

    def claim_pending_retry(pending_key, wait)
      ttl = [ (wait + PENDING_TTL_BUFFER.to_f).ceil, 1 ].max

      Sidekiq.redis do |conn|
        conn.call("EVAL", CLAIM_PENDING_SCRIPT, 1, pending_key, job_id, ttl) == 1
      end
    end
end
