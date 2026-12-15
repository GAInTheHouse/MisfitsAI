# frozen_string_literal: true

Then("the {string} stepper step should be complete") do |step_name|
  expect(page).to have_css("[data-stepper-step='#{step_name.downcase}'][data-complete='true']")
end

Then("the {string} stepper step should be incomplete") do |step_name|
  expect(page).to have_css("[data-stepper-step='#{step_name.downcase}'][data-complete='false']")
end

Then("the setup stepper should not be visible") do
  expect(page).not_to have_css("[data-stepper-step]")
end

Then("I should see the mobile tab bar") do
  expect(page).to have_css("nav.md\\:hidden")
end
