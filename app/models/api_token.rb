class ApiToken < ApplicationRecord
  MINIMUM_RESPONSE_TIME = 0.2

  belongs_to :account

  validates :name, presence: true
  validates :token_digest, presence: true, uniqueness: true

  def self.generate_for(account, name:)
    start = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    token, digest = loop do
      raw = SecureRandom.hex(64)
      t = "gd_#{raw}"
      d = Digest::SHA256.hexdigest(t)
      break [t, d] unless exists?(token_digest: d)
    end

    record = create!(
      account: account,
      name: name,
      token_prefix: token[0, 14],
      token_digest: digest
    )

    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
    sleep(MINIMUM_RESPONSE_TIME - elapsed) if elapsed < MINIMUM_RESPONSE_TIME

    [record, token]
  end

  def self.authenticate(token)
    return nil if token.blank?
    digest = Digest::SHA256.hexdigest(token)
    find_by(token_digest: digest)
  end

  def touch_usage!(ip: nil)
    update_columns(last_used_at: Time.current, last_used_ip: ip)
  end
end
