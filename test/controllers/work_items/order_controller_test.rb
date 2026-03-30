require "test_helper"

class WorkItems::OrderControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @project = Project.create!(name: "Test", path: "/work/gregs-project-dashboard")
    @item_a = @project.work_items.create!(title: "Item A", branch_name: "a")
    @item_b = @project.work_items.create!(title: "Item B", branch_name: "b")
    @item_c = @project.work_items.create!(title: "Item C", branch_name: "c")
  end

  test "PATCH update sets priority_position in order" do
    patch work_items_order_url,
      params: { ids: [@item_b.id, @item_a.id] },
      as: :json

    assert_response :ok

    assert_equal 1, @item_b.reload.priority_position
    assert_equal 2, @item_a.reload.priority_position
    assert_nil @item_c.reload.priority_position
  end

  test "PATCH update nullifies items removed from prioritized list" do
    @item_c.update!(priority_position: 1)
    @item_a.update!(priority_position: 2)

    patch work_items_order_url,
      params: { ids: [@item_b.id] },
      as: :json

    assert_response :ok

    assert_equal 1, @item_b.reload.priority_position
    assert_nil @item_c.reload.priority_position
    assert_nil @item_a.reload.priority_position
  end

  test "PATCH update enqueues WorkItemSyncJob for each ranked item" do
    patch work_items_order_url,
      params: { ids: [@item_b.id, @item_a.id] },
      as: :json

    assert_response :ok

    assert_enqueued_with(job: WorkItemSyncJob, args: [@item_b.id])
    assert_enqueued_with(job: WorkItemSyncJob, args: [@item_a.id])

    # Unranked item should not get a sync job
    enqueued_item_ids = enqueued_jobs.select { |j| j["job_class"] == "WorkItemSyncJob" }
      .map { |j| j["arguments"].first }
    assert_not_includes enqueued_item_ids, @item_c.id
  end

  test "PATCH update with empty ids does not enqueue any sync jobs" do
    @item_a.update!(priority_position: 1)

    assert_no_enqueued_jobs(only: WorkItemSyncJob) do
      patch work_items_order_url,
        params: { ids: [] },
        as: :json
    end
  end

  test "PATCH update with empty ids clears all positions" do
    @item_a.update!(priority_position: 1)
    @item_b.update!(priority_position: 2)

    patch work_items_order_url,
      params: { ids: [] },
      as: :json

    assert_response :ok

    assert_nil @item_a.reload.priority_position
    assert_nil @item_b.reload.priority_position
  end
end
