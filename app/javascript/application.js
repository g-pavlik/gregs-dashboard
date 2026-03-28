// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import "@hotwired/turbo-rails"
import "controllers"
import consumer from "channels/consumer"
import StimulusReflex, { initialize } from "stimulus_reflex"
import { application } from "controllers/application"

initialize(application, { consumer })
