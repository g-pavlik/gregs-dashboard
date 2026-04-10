module ApplicationHelper
  def sync_mode
    ENV["GD_SYNC_MODE"] == "push" ? :push : :pull
  end
end
