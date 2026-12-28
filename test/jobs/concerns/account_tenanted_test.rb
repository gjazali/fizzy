require "test_helper"

class AccountTenantedTest < ActiveJob::TestCase
  class TestTenantedJob < ApplicationJob
    cattr_accessor :observed_accounts, default: []

    def perform
      self.class.observed_accounts << Current.account
    end
  end

  setup do
    TestTenantedJob.observed_accounts = []
  end

  test "serializes account as a native JSON string accepted by Sidekiq strict args" do
    account = accounts("37s")

    serialized = Current.with_account(account) { TestTenantedJob.new.serialize }

    assert_kind_of String, serialized["account"]
    assert_equal account.to_gid.to_s, serialized["account"]
    assert_sidekiq_json_safe(TestTenantedJob, serialized)
  end

  test "serializes nil account as JSON safe when unscoped" do
    serialized = Current.with_account(nil) { TestTenantedJob.new.serialize }

    assert_nil serialized["account"]
    assert_sidekiq_json_safe(TestTenantedJob, serialized)
  end

  test "restores account context after JSON round-trip" do
    account = accounts("37s")
    payload = Current.with_account(account) { JSON.parse(JSON.generate(TestTenantedJob.new.serialize)) }

    Current.with_account(nil) do
      ActiveJob::Base.execute(payload)
    end

    assert_equal [ account ], TestTenantedJob.observed_accounts
  end

  test "preserves account string when re-serialized before account resolution" do
    account = accounts("37s")
    payload = Current.with_account(account) { JSON.parse(JSON.generate(TestTenantedJob.new.serialize)) }

    reserialized = Current.with_account(nil) do
      job = ActiveJob::Base.deserialize(payload)
      job.serialize
    end

    assert_equal account.to_gid.to_s, reserialized["account"]
    assert_sidekiq_json_safe(TestTenantedJob, reserialized)
  end

  private
    def assert_sidekiq_json_safe(job_class, serialized)
      util = Object.new.extend(Sidekiq::JobUtil)
      assert_nothing_raised do
        util.verify_json(
          "class" => Sidekiq::ActiveJob::Wrapper,
          "wrapped" => job_class,
          "queue" => serialized["queue_name"],
          "args" => [ serialized ]
        )
      end
    end
end
