module Settings
  class ProjectListComponent < ViewComponent::Base
    def initialize(projects:)
      @projects = projects
    end

    attr_reader :projects
  end
end
