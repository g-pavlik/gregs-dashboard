class AddPrReviewThreadCountToWorkItems < ActiveRecord::Migration[8.1]
  def change
    add_column :work_items, :gh_pr_review_thread_count, :integer
  end
end
