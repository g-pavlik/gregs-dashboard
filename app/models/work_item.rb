class WorkItem < ApplicationRecord
  has_ancestry

  belongs_to :project, touch: true

  validates :project, presence: true

  scope :active, -> { where(archived: false) }
  scope :ranked, -> { where.not(priority_position: nil).order(:priority_position) }
  scope :unranked, -> { where(priority_position: nil) }
end
