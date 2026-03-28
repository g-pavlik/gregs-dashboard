# Pin npm packages by running ./bin/importmap

pin "application"
pin "@hotwired/turbo-rails", to: "turbo.min.js"
pin "@hotwired/stimulus", to: "stimulus.min.js"
pin "@hotwired/stimulus-loading", to: "stimulus-loading.js"
pin_all_from "app/javascript/controllers", under: "controllers"
pin "cable_ready", to: "https://ga.jspm.io/npm:cable_ready@5.0.5/dist/cable_ready.js"
pin "stimulus_reflex", to: "https://ga.jspm.io/npm:stimulus_reflex@3.5.2/dist/stimulus_reflex.js"
pin "morphdom", to: "https://ga.jspm.io/npm:morphdom@2.7.4/dist/morphdom-esm.js"
pin "@rails/actioncable", to: "actioncable.esm.js"
