# frozen_string_literal: true

When("I regenerate the week") do
  visit outfits_path
  click_button "Regenerate week"
end

When("I hide {string} from the outfit detail") do |garment_name|
  garment = @user.garments.find_by!(name: garment_name)
  plan = @user.week_plans.order(:week_start).last
  rec = plan.outfit_recommendations.includes(:top, :bottom, :dress, :outerwear, :shoes).detect do |r|
    r.garments_in_display_order.map(&:id).include?(garment.id)
  end
  if rec
    visit outfits_path(day: (rec.date - plan.week_start).to_i)
  end
  find("button[title='#{garment_name}']").click
  within("dialog[open], dialog:not([style*='display: none'])") do
    within(find("p.font-medium", exact_text: garment_name).ancestor("div.flex.items-center")) do
      click_button "Hide from outfits"
    end
  end
end

Then("{string} should be hidden from recommendations") do |garment_name|
  garment = @user.garments.find_by!(name: garment_name)
  expect(garment.reload.hidden_from_recommendations).to be true
end

Given("Monday has an outfit with no bottom") do
  plan = Planner::WeekPlanner.ensure_week!(user: @user)
  top = @user.garments.find_by(category: "top") ||
        create(:garment, user: @user, category: "top", name: "Plain Top",
               formality: "casual", source: "manual", image_status: "placeholder")
  date = plan.week_start
  plan.outfit_recommendations.find_or_initialize_by(date: date, segment_index: 0).tap do |r|
    r.event_type         = "casual"
    r.top                = top
    r.bottom             = nil
    r.dress              = nil
    r.outerwear          = nil
    r.shoes              = nil
    r.explanation_status = "ready"
    r.preview_status     = "none"
    r.save!
  end
end

Then("I should see a link to {string}") do |path|
  expect(page).to have_link(href: path)
end

When("I click the {string} day tab") do |day_abbr|
  find("[role='tablist'] [role='tab']", text: /\A#{Regexp.escape(day_abbr)}\b/).click
end

When("I click {string} in Week at a glance") do |day_abbr|
  within("section[aria-label='Week at a glance']") do
    find("button", text: /\A#{Regexp.escape(day_abbr)}\b/).click
  end
end

Then("the {string} day tab should be selected") do |day_abbr|
  tab = find("[role='tablist'] [role='tab']", text: /\A#{Regexp.escape(day_abbr)}\b/)
  expect(tab["aria-selected"]).to eq("true")
  expect(tab[:class]).to include("active")
  expect(tab[:class]).to include("cursor-pointer")
end

Then("the active outfit panel should show {string}") do |garment_name|
  panel = find("[data-controller='shared--tabs'] > [data-shared--tabs-target='panel']:not([hidden])")
  expect(panel).to have_css("button[title='#{garment_name}']")
end

Then("the active outfit panel should not show {string}") do |garment_name|
  panel = find("[data-controller='shared--tabs'] > [data-shared--tabs-target='panel']:not([hidden])")
  expect(panel).not_to have_css("button[title='#{garment_name}']")
end
