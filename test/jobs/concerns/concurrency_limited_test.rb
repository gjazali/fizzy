require "test_helper"

class ConcurrencyLimitedTest < ActiveJob::TestCase
  class FakeRedis
    attr_reader :calls, :store

    def initialize(store: {}, release_error: nil)
      @store = store
      @release_error = release_error
      @calls = []
    end

    def call(*args)
      @calls << args
      command = args.first

      if command == "SET"
        key, value = args[1], args[2]
        if args.include?("NX") && @store.key?(key)
          nil
        else
          @store[key] = value
          "OK"
        end
      elsif command == "EVAL"
        script = args[1]

        if script == ConcurrencyLimited::ACQUIRE_SCRIPT
          lock_key, pending_key, token = args[3], args[4], args[5]
          if @store.key?(lock_key)
            0
          else
            @store[lock_key] = token
            @store.delete(pending_key)
            1
          end
        elsif script == ConcurrencyLimited::CLAIM_PENDING_SCRIPT
          pending_key, job_id = args[3], args[4]
          if !@store.key?(pending_key) || @store[pending_key] == job_id
            @store[pending_key] = job_id
            1
          else
            0
          end
        elsif script == ConcurrencyLimited::RELEASE_SCRIPT
          raise @release_error if @release_error

          key, token = args[3], args[4]
          if @store[key] == token
            @store.delete(key)
            1
          else
            0
          end
        end
      end
    end
  end

  class TestLockedJob < ApplicationJob
    include ConcurrencyLimited

    limits_concurrency key: ->(owner, _should_raise = false) { owner }, duration: 2.minutes, retry_wait: 5.seconds

    cattr_accessor :performed_with, default: []

    def perform(owner, should_raise = false)
      self.class.performed_with << owner
      raise "boom" if should_raise
    end
  end

  class TestCoalescedJob < ApplicationJob
    include ConcurrencyLimited

    limits_concurrency key: ->(owner) { owner }, duration: 2.minutes, retry_wait: 5.seconds, coalesce: true

    cattr_accessor :performed_with, default: []

    def perform(owner)
      self.class.performed_with << owner
    end
  end

  class TestShortDurationJob < ApplicationJob
    include ConcurrencyLimited

    limits_concurrency key: ->(owner) { owner }, duration: 0.seconds, retry_wait: 5.seconds

    def perform(_owner)
    end
  end

  setup do
    TestLockedJob.performed_with = []
    TestCoalescedJob.performed_with = []
  end

  test "acquires lock, runs job, and releases lock with matching token" do
    account = accounts("37s")
    redis = FakeRedis.new

    with_fake_redis(redis) do
      job = TestLockedJob.new(account)
      job.stubs(:sidekiq_adapter?).returns(true)
      job.perform_now
    end

    assert_equal [ account ], TestLockedJob.performed_with
    assert_equal 2, redis.calls.size

    set_call, eval_call = redis.calls
    expected_key = "fizzy:test:concurrency:#{TestLockedJob.name}:#{account.to_global_id}"
    assert_equal "SET", set_call[0]
    assert_equal expected_key, set_call[1]
    assert_equal [ "NX", "EX", 120 ], set_call[3..5]

    assert_equal [ "EVAL", ConcurrencyLimited::RELEASE_SCRIPT, 1, expected_key, set_call[2] ], eval_call
    assert_empty redis.store
  end

  test "reschedules with jittered wait without performing when lock is already held" do
    account = accounts("37s")
    expected_key = "fizzy:test:concurrency:#{TestLockedJob.name}:#{account.to_global_id}"
    redis = FakeRedis.new(store: { expected_key => "holder-token" })

    with_fake_redis(redis) do
      job = TestLockedJob.new(account)
      job.stubs(:sidekiq_adapter?).returns(true)

      captured_wait = nil
      job.expects(:retry_job).with do |options|
        captured_wait = options[:wait]
        true
      end.once

      job.perform_now

      assert_operator captured_wait, :>=, 5.0
      assert_operator captured_wait, :<=, 7.5
    end

    assert_empty TestLockedJob.performed_with
    assert_equal [ "SET" ], redis.calls.map(&:first)
  end

  test "coalescing job clears pending marker on acquire and drops duplicate waiting retries" do
    account = accounts("37s")
    lock_key = "fizzy:test:concurrency:#{TestCoalescedJob.name}:#{account.to_global_id}"
    pending_key = "#{lock_key}:pending"
    redis = FakeRedis.new(store: { lock_key => "holder-token" })

    with_fake_redis(redis) do
      first_waiter = TestCoalescedJob.new(account)
      first_waiter.stubs(:sidekiq_adapter?).returns(true)

      assert_enqueued_with(job: TestCoalescedJob, args: [ account ]) do
        first_waiter.perform_now
      end
      assert_equal first_waiter.job_id, redis.store[pending_key]

      second_waiter = TestCoalescedJob.new(account)
      second_waiter.stubs(:sidekiq_adapter?).returns(true)

      assert_no_enqueued_jobs(only: TestCoalescedJob) do
        second_waiter.perform_now
      end

      assert_enqueued_with(job: TestCoalescedJob, args: [ account ]) do
        first_waiter.perform_now
      end

      redis.store.delete(lock_key)
      first_waiter.perform_now
    end

    assert_equal [ account ], TestCoalescedJob.performed_with
    assert_empty redis.store
  end

  test "coalescing job releases pending marker when retry_job raises" do
    account = accounts("37s")
    lock_key = "fizzy:test:concurrency:#{TestCoalescedJob.name}:#{account.to_global_id}"
    pending_key = "#{lock_key}:pending"
    redis = FakeRedis.new(store: { lock_key => "holder-token" })

    with_fake_redis(redis) do
      waiter = TestCoalescedJob.new(account)
      waiter.stubs(:sidekiq_adapter?).returns(true)
      waiter.stubs(:retry_job).raises(RedisClient::CannotConnectError, "down")

      assert_raises(RedisClient::CannotConnectError) { waiter.perform_now }
    end

    assert_not redis.store.key?(pending_key)
  end

  test "clamps lock TTL to at least one second" do
    account = accounts("37s")
    redis = FakeRedis.new

    with_fake_redis(redis) do
      job = TestShortDurationJob.new(account)
      job.stubs(:sidekiq_adapter?).returns(true)
      job.perform_now
    end

    set_call = redis.calls.first
    assert_equal 1, set_call[5]
  end

  test "releases lock even when perform raises" do
    account = accounts("37s")
    redis = FakeRedis.new

    with_fake_redis(redis) do
      job = TestLockedJob.new(account, true)
      job.stubs(:sidekiq_adapter?).returns(true)

      assert_raises(RuntimeError) { job.perform_now }
    end

    assert_equal [ "SET", "EVAL" ], redis.calls.map(&:first)
    assert_empty redis.store
  end

  test "reports Redis error on unlock without failing the completed job" do
    account = accounts("37s")
    redis = FakeRedis.new(release_error: RedisClient::CannotConnectError.new("down"))
    Rails.error.expects(:report).once

    with_fake_redis(redis) do
      job = TestLockedJob.new(account)
      job.stubs(:sidekiq_adapter?).returns(true)

      assert_nothing_raised { job.perform_now }
    end

    assert_equal [ account ], TestLockedJob.performed_with
  end

  test "skips Redis locking under non-Sidekiq adapters" do
    account = accounts("37s")
    Sidekiq.expects(:redis).never

    TestLockedJob.perform_now(account)

    assert_equal [ account ], TestLockedJob.performed_with
  end

  private
    def with_fake_redis(redis)
      original = Sidekiq.method(:redis)
      Sidekiq.define_singleton_method(:redis) { |&block| block.call(redis) }
      yield
    ensure
      Sidekiq.define_singleton_method(:redis, original)
    end
end
