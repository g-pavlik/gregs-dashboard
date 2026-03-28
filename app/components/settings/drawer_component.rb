module Settings
  class DrawerComponent < ViewComponent::Base
    def initialize(open: false)
      @open = open
    end

    def open?
      @open
    end
  end
end
