# frozen_string_literal: true

require "rails_helper"

RSpec.describe "shared/_flash" do
  it "renders an alert that can take focus and does not wrap itself in #flash" do
    controller.flash[:alert] = "Invalid email or password."

    render partial: "shared/flash"

    expect(rendered).to have_css(
      '[role="alert"][tabindex="-1"][autofocus][data-shared--flash-target="alert"]',
      text: "Invalid email or password."
    )
    expect(rendered).not_to have_css("#flash")
    expect(rendered).not_to include('id="flash"')
  end

  [
    "Signed in successfully.",
    "Welcome to your wardrobe!"
  ].each do |message|
    it "renders #{message.inspect} as a polite status without autofocus" do
      controller.flash[:notice] = message

      render partial: "shared/flash"

      expect(rendered).to have_css('[role="status"][aria-live="polite"][tabindex="-1"]', text: message)
      expect(rendered).not_to include("autofocus")
    end
  end

  it "skips a non-string flash such as the Devise timeout flag" do
    controller.flash[:alert] = "Invalid email or password."
    controller.flash[:timedout] = true

    render partial: "shared/flash"

    expect(rendered).to have_css('[role="alert"]', count: 1, text: "Invalid email or password.")
    expect(rendered).not_to include("true")
  end

  it "renders no live region when the flash is empty" do
    render partial: "shared/flash"

    expect(rendered).not_to have_css("[role]")
    expect(rendered).not_to include('id="flash"')
  end
end
