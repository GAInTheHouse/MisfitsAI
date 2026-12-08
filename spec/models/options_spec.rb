# frozen_string_literal: true

require "rails_helper"

RSpec.describe Options do
  it "reloads the memoized options file" do
    expect(described_class.fetch(:event_types)).to be_present

    described_class.reload!

    expect(described_class.fetch(:event_types)).to be_present
  end
end
