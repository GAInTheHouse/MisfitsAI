# frozen_string_literal: true

When("I choose gender {string} in the personal section") do |gender|
  within "#profile_personal" do
    choose gender, allow_label_click: true
  end
end

When("I click {string} in the personal section") do |label|
  within "#profile_personal" do
    click_button label
  end
end

When("I click {string} in the measurements section") do |label|
  within "#profile_measurements" do
    click_button label
  end
end

When("I click {string} in the style section") do |label|
  within "#profile_style" do
    click_button label
  end
end

When("I click {string} in the sizes section") do |label|
  within "#profile_sizes" do
    click_button label
  end
end

When("I select {string} as both a favorite and an avoided color") do |color|
  within "#profile_style" do
    find("input[name='user_profile[favorite_colors][]'][value='#{color.downcase}']", visible: :any).trigger("click")
    find("input[name='user_profile[avoided_colors][]'][value='#{color.downcase}']", visible: :any).trigger("click")
  end
end

When("I select {string} as my top size") do |size|
  within "#profile_sizes" do
    choose "top_size_#{size.downcase}", allow_label_click: true
  end
end

When("I select {string} as my bottom size") do |size|
  within "#profile_sizes" do
    choose "bottom_size_#{size.downcase}", allow_label_click: true
  end
end

When("I change the {string} field to {string}") do |field, value|
  choose value, allow_label_click: true if field == "Gender"
end

Then("I should see the Save bar") do
  expect(page).to have_css("[data-shared--dirty-form-target='bar']:not([hidden])")
end

Then("the {string} field should be reverted") do |_field|
  expect(page).not_to have_css("[data-shared--dirty-form-target='bar']:not([hidden])")
end

When("I click the {string} skin tone swatch") do |label|
  within "#profile_style" do
    find("label[title='#{label}'] .swatch").click
  end
end

Then("the {string} skin tone swatch should be highlighted before saving") do |label|
  within "#profile_style" do
    swatch = find("label[title='#{label}'] .swatch")
    expect(swatch.evaluate_script("getComputedStyle(this).borderColor")).to eq("rgb(27, 27, 25)")
  end
end

Then("the {string} skin tone swatch should not be highlighted") do |label|
  within "#profile_style" do
    swatch = find("label[title='#{label}'] .swatch")
    expect(swatch.evaluate_script("getComputedStyle(this).borderColor")).to eq("rgb(217, 217, 212)")
  end
end

When("I click the {string} favorite color swatch") do |color|
  within "#profile_style" do
    find("label[title='#{color} (favorite)'] .swatch").click
  end
end

Then("the {string} favorite color swatch should be highlighted before saving") do |color|
  within "#profile_style" do
    swatch = find("label[title='#{color} (favorite)'] .swatch")
    expect(swatch.evaluate_script("getComputedStyle(this).borderColor")).to eq("rgb(27, 27, 25)")
  end
end

Then("the {string} favorite color swatch should not be highlighted") do |color|
  within "#profile_style" do
    swatch = find("label[title='#{color} (favorite)'] .swatch")
    expect(swatch.evaluate_script("getComputedStyle(this).borderColor")).to eq("rgb(217, 217, 212)")
  end
end

When("I click the {string} avoided color swatch") do |color|
  within "#profile_style" do
    find("label[title='#{color} (avoided)'] .swatch").click
  end
end

Then("the {string} avoided color swatch should be highlighted before saving") do |color|
  within "#profile_style" do
    swatch = find("label[title='#{color} (avoided)'] .swatch")
    expect(swatch.evaluate_script("getComputedStyle(this).borderColor")).to eq("rgb(27, 27, 25)")
  end
end

# Issue #122: favorite and avoided color names, and a visible white ring.
Then("each profile color row shows these names under the dots:") do |table|
  names = table.raw.flatten.map(&:strip)
  within "#profile_style" do
    [ "Favorite colors", "Avoided colors" ].each do |legend|
      within(:fieldset, legend) do
        names.each do |name|
          field = find_field(name, type: "checkbox", visible: :all)
          label = field.find(:xpath, "ancestor::label[1]")
          expect(label).to have_css("span.swatch.mb-1")
          expect(label.text).to eq(name)
          expect(field.value).to eq(name.downcase)
        end
      end
    end
  end
end

Then("the unchecked white swatches should have a darker border") do
  within "#profile_style" do
    %w[favorite avoided].each do |role|
      swatch = find("label[title='White (#{role})'] .swatch")
      expect(swatch.evaluate_script("getComputedStyle(this).borderColor")).to eq("rgb(111, 112, 107)")
    end
  end
end

Then("the {string} favorite color should submit {string}") do |color, value|
  within "#profile_style" do
    input = find("label[title='#{color} (favorite)'] input", visible: :all)
    expect(input.value).to eq(value)
    expect(input).to be_checked
  end
end

# Issue #56: shoe size and its sizing system.
When("I enter {string} as my shoe size in the {string} system") do |size, system|
  within "#profile_sizes" do
    fill_in "Shoe size", with: size
    select system, from: "Sizing system"
  end
end

When("I enter {string} as my shoe size without a sizing system") do |size|
  within "#profile_sizes" do
    fill_in "Shoe size", with: size
    select "Choose…", from: "Sizing system"
  end
end

Then("my shoe size should be saved as {string} in the {string} system") do |size, system|
  expect(@user.profile.reload).to have_attributes(shoe_size: size, shoe_size_system: system)
end

Then("my shoe size should not be saved") do
  expect(@user.profile.reload.shoe_size).to be_nil
end

# Issue #88: confirmed photos of the user's face.
When("I upload {string} and {string} as photos of my face") do |first, second|
  within "#face_references" do
    attach_file "Photos of your face", [
      Rails.root.join("spec/fixtures/files/#{first}"),
      Rails.root.join("spec/fixtures/files/#{second}")
    ]
    click_button "Save photos"
  end
end

When("I upload {string} as a photo of my face") do |filename|
  within "#face_references" do
    attach_file "Photos of your face", Rails.root.join("spec/fixtures/files/#{filename}")
    click_button "Save photos"
  end
end

When("I remove a saved face photo") do
  within "#face_references" do
    click_button "Remove photo 1 of 1", exact: true
  end
end

When("I remove face photo {int} of {int}") do |position, total|
  ordered = @user.profile.reload.face_references.attachments.order(:id).to_a
  expect(ordered.size).to eq(total)
  @removed_face_attachment_id = ordered.fetch(position - 1).id
  @kept_face_attachment_ids = ordered.map(&:id) - [ @removed_face_attachment_id ]
  within "#face_references" do
    click_button "Remove photo #{position} of #{total}", exact: true
  end
end

Then("only the earlier face photo should remain") do
  remaining = @user.profile.reload.face_references.attachments.order(:id).map(&:id)
  expect(remaining).to eq(@kept_face_attachment_ids)
  expect(remaining).not_to include(@removed_face_attachment_id)
end

Then("I should have {int} saved face photo(s)") do |count|
  expect(@user.profile.reload.face_references.attachments.count).to eq(count)
end

# Issue #57: metric / imperial body measurements.
When("I choose {string} units for my measurements") do |label|
  within("#profile_measurements") { choose label, allow_label_click: true }
end

Then("the {string} measurement should show {string}") do |label, value|
  within("#profile_measurements") { expect(page).to have_field(label, with: value) }
end

Then("my measurements should be stored as {float} cm and {float} kg") do |cm, kg|
  measurement = @user.reload.body_measurement
  expect(measurement.height_cm).to eq(BigDecimal(cm.to_s))
  expect(measurement.weight_kg).to eq(BigDecimal(kg.to_s))
end
