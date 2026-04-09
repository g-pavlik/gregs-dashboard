require "test_helper"

class TmuxPollJobTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  include WorkItemTestHelper

  setup do
    @project = Project.create!(name: "Test", path: "/work/test-repo", tmux_socket_path: "/tmp/tmux-test")
    @job = TmuxPollJob.new
  end

  test "broadcasts refresh when tmux sessions change" do
    create_work_item_with_branch(
      project: @project, branch_name: "feature",
      title: "Feature", worktree_path: "/work/feature"
    )

    # Stub tmux to return a session
    TmuxSyncJob.define_method(:`) { |_| "my-session:/work/feature\n" }

    refresh_count = 0
    original = Turbo::StreamsChannel.method(:broadcast_refresh_to)
    Turbo::StreamsChannel.define_singleton_method(:broadcast_refresh_to) do |*args, **kwargs|
      refresh_count += 1
    end

    @job.perform(@project)

    assert_equal 1, refresh_count
  ensure
    Turbo::StreamsChannel.define_singleton_method(:broadcast_refresh_to, original)
    TmuxSyncJob.remove_method(:`) if TmuxSyncJob.method_defined?(:`, false)
  end

  test "does not broadcast when sessions unchanged" do
    create_work_item_with_branch(
      project: @project, branch_name: "feature",
      title: "Feature", worktree_path: "/work/feature"
    )

    # Stub tmux to return nothing
    TmuxSyncJob.define_method(:`) { |_| "" }

    refresh_count = 0
    original = Turbo::StreamsChannel.method(:broadcast_refresh_to)
    Turbo::StreamsChannel.define_singleton_method(:broadcast_refresh_to) do |*args, **kwargs|
      refresh_count += 1
    end

    @job.perform(@project)

    assert_equal 0, refresh_count
  ensure
    Turbo::StreamsChannel.define_singleton_method(:broadcast_refresh_to, original)
    TmuxSyncJob.remove_method(:`) if TmuxSyncJob.method_defined?(:`, false)
  end

  test "reschedules itself" do
    TmuxSyncJob.define_method(:`) { |_| "" }

    @job.perform(@project)

    assert_enqueued_with(job: TmuxPollJob, args: [@project])
  ensure
    TmuxSyncJob.remove_method(:`) if TmuxSyncJob.method_defined?(:`, false)
  end
end
