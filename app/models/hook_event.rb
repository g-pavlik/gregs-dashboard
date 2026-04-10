class HookEvent < ApplicationRecord
  belongs_to :account
  belongs_to :project, optional: true

  scope :recent, -> { order(created_at: :desc).limit(20) }

  def action_list
    JSON.parse(actions || "[]")
  end
end
