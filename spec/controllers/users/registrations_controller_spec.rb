# frozen_string_literal: true

require "rails_helper"

RSpec.describe Users::RegistrationsController, type: :controller do
  include Devise::Test::ControllerHelpers

  before { @request.env["devise.mapping"] = Devise.mappings[:user] }

  # User is not Devise confirmable, so a request never reaches the inactive hook.
  # after_sign_up_path_for is only reached by a real registration, which Cucumber covers;
  # both hooks are invoked here so the file stays covered without that browser run.
  it "sends signup to the same path as sign-in" do
    user = create(:user, :onboarded)
    destination = controller.send(:after_sign_in_path_for, user)

    expect(controller.send(:after_sign_up_path_for, user)).to eq(destination)
    expect(controller.send(:after_inactive_sign_up_path_for, user)).to eq(destination)
  end
end
