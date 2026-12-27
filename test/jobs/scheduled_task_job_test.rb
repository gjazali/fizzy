require "test_helper"

class ScheduledTaskJobTest < ActiveJob::TestCase
  test "schedule.yml has valid cron expressions, queues, classes, and allowlisted tasks" do
    sidekiq_queues = YAML.safe_load(ERB.new(Rails.root.join("config/sidekiq.yml").read).result).fetch("queues")
    schedule = YAML.safe_load(ERB.new(Rails.root.join("config/schedule.yml").read).result)

    assert_operator schedule.size, :>=, 15

    schedule.each do |name, entry|
      assert_not_nil Fugit.parse_cron(entry["cron"]), "#{name}: invalid cron #{entry["cron"].inspect}"
      assert_includes sidekiq_queues, entry["queue"], "#{name}: queue #{entry["queue"].inspect} not in config/sidekiq.yml"

      job_class = entry["class"].constantize
      assert_operator job_class, :<, ActiveJob::Base, "#{name}: #{job_class} must inherit from ActiveJob::Base"

      if job_class == ScheduledTaskJob
        task_name = Array(entry["args"]).first
        assert_includes ScheduledTaskJob::TASKS.keys, task_name, "#{name}: unknown task #{task_name.inspect}"
      end
    end
  end

  test "executes an allowlisted scheduled task" do
    MagicLink.expects(:cleanup).once

    ScheduledTaskJob.perform_now("cleanup_magic_links")
  end

  test "disables Sidekiq retries because cron schedules the next run" do
    assert_equal false, ScheduledTaskJob.get_sidekiq_options["retry"]
  end

  test "raises on unknown task name" do
    assert_raises(ArgumentError) do
      ScheduledTaskJob.perform_now("unknown_task")
    end
  end
end
