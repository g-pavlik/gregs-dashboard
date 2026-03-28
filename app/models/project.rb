class Project < ApplicationRecord
  validates :name, presence: true
  validates :path, presence: true
  validates :main_branch, presence: true

  def self.current
    first_or_initialize(name: "My Project", main_branch: "master")
  end
end
