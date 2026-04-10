class HookEventsController < ApplicationController
  def index
    @events = @account.hook_events.recent.includes(:project)
  end
end
