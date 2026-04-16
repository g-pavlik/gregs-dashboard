class UnrankedItemsController < ApplicationController
  include WorkItemGrouping

  PER_PAGE = 5
  layout false

  def index
    redirect_to root_path and return unless turbo_frame_request?

    @show_project = @visible_project_ids.size > 1
    @hidden_statuses = (params[:hide].presence || "").split(",") & WorkItem::STATUSES

    scope = visible_work_items.active.unranked.roots.includes(:branches).by_importance
    @available_statuses = WorkItem::STATUSES.select { |s| scope.public_send("status_#{s}").exists? }

    filtered = scope.excluding_statuses(@hidden_statuses)

    @page = [params.fetch(:page, 1).to_i, 1].max
    @total_pages = [(filtered.count / PER_PAGE.to_f).ceil, 1].max
    @page = [@page, @total_pages].min
    @stacks = group_into_stacks(
      flatten_with_children(filtered.offset((@page - 1) * PER_PAGE).limit(PER_PAGE))
    )
  end
end
