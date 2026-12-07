# frozen_string_literal: true

# Issue #56: which sizing system user_profiles.shoe_size is in (US, UK, EU, India, Other). No backfill: a size saved
# before this has no system, and Profile asks the user to pick one.
class AddShoeSizeSystemToUserProfiles < ActiveRecord::Migration[8.0]
  def change
    add_column :user_profiles, :shoe_size_system, :string
  end
end
