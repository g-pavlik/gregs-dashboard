class Account < ApplicationRecord
  has_many :projects, dependent: :destroy
  has_many :api_tokens, dependent: :destroy
  has_many :hook_events, dependent: :destroy

  def self.current
    first_or_create!
  end
end
