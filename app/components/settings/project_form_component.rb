module Settings
  class ProjectFormComponent < ViewComponent::Base
    def initialize(project:)
      @project = project
    end

    attr_reader :project
  end
end
