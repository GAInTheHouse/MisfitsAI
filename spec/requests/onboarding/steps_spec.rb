# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Onboarding steps", type: :request do
  let(:user) { create(:user, :new_user) }

  before { sign_in user }

  it "saves optional measurements while leaving step 0" do
    patch onboarding_path, params: {
      user_profile: { gender: "female", birthday: "1990-01-15" },
      body_measurement: { measurement_system: "metric", height_cm: "170", weight_kg: "65" }
    }

    expect(response).to redirect_to(onboarding_path)
    expect(user.reload.onboarding_step).to eq(1)
    expect(user.body_measurement).to have_attributes(height_cm: 170, weight_kg: 65)
  end

  it "stays on step 0 when measurements are posted without a dress-for choice" do
    patch onboarding_path, params: {
      body_measurement: { measurement_system: "metric", height_cm: "168" }
    }

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Choose Women&#39;s, Men&#39;s, or Non-binary")
    expect(response.body).to include("(required)")
    user.reload
    expect(user.onboarding_step).to eq(0)
    expect(user.profile.gender).to be_nil
    expect(user.body_measurement).to be_nil
  end

  it "stays on step 0 when a birthday is posted without a dress-for choice" do
    patch onboarding_path, params: { user_profile: { birthday: "1990-01-15" } }

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Choose Women&#39;s, Men&#39;s, or Non-binary")
    expect(response.body).to include("(required)")
    user.reload
    expect(user.onboarding_step).to eq(0)
    expect(user.profile.gender).to be_nil
    expect(user.profile.birthday).to be_nil
    expect(user.body_measurement).to be_nil
  end

  it "saves optional measurements while leaving step 0 with Men's" do
    patch onboarding_path, params: {
      user_profile: { gender: "male", birthday: "1990-01-15" },
      body_measurement: { measurement_system: "metric", height_cm: "170", weight_kg: "65" }
    }

    expect(response).to redirect_to(onboarding_path)
    expect(user.reload.onboarding_step).to eq(1)
    expect(user.profile.gender).to eq("male")
    expect(user.body_measurement).to have_attributes(height_cm: 170, weight_kg: 65)
  end

  it "saves optional measurements while leaving step 0 with Non-binary" do
    patch onboarding_path, params: {
      user_profile: { gender: "other", birthday: "1990-01-15" },
      body_measurement: { measurement_system: "metric", height_cm: "170", weight_kg: "65" }
    }

    expect(response).to redirect_to(onboarding_path)
    expect(user.reload.onboarding_step).to eq(1)
    expect(user.profile.gender).to eq("other")
    expect(user.body_measurement).to have_attributes(height_cm: 170, weight_kg: 65)
  end

  it "re-renders step 0 when the birthday is invalid" do
    patch onboarding_path, params: { user_profile: { gender: "female", birthday: "not-a-date" } }

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Use YYYY-MM-DD format")
    expect(user.reload.onboarding_step).to eq(0)
  end

  it "offers metric and imperial units on step 0" do
    get onboarding_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include(
      "Metric (cm, kg)", "US / Imperial (ft, in, lb)", "Height (cm)", "Height (ft)"
    )
  end

  it "saves imperial measurements and shows them on the profile" do
    patch onboarding_path, params: {
      user_profile: { gender: "female" },
      body_measurement: { measurement_system: "imperial", height_ft: "5", height_in: "10", weight_lb: "165" }
    }

    expect(response).to redirect_to(onboarding_path)
    expect(user.reload.onboarding_step).to eq(1)
    expect(user.body_measurement).to have_attributes(
      measurement_system: "imperial", height_cm: BigDecimal("177.8"), weight_kg: BigDecimal("74.84")
    )

    get profile_path
    html = Nokogiri::HTML(response.body)
    expect(html.at_css("#measurement_system_imperial").key?("checked")).to be(true)
    expect(html.at_css("#height_ft")["value"]).to eq("5")
  end

  it "stays on step 0 when an imperial weight is out of range" do
    patch onboarding_path, params: {
      user_profile: { gender: "female", birthday: "1990-01-15" },
      body_measurement: { measurement_system: "imperial", weight_lb: "900" }
    }

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Weight must be between 44 and 661 lb")
    expect(user.reload.onboarding_step).to eq(0)
    expect(user.body_measurement).to be_nil
  end

  it "advances without a measurement when imperial is chosen and every field is blank" do
    patch onboarding_path, params: {
      user_profile: { gender: "female" },
      body_measurement: { measurement_system: "imperial", height_ft: "", weight_lb: "" }
    }

    expect(response).to redirect_to(onboarding_path)
    expect(user.reload.onboarding_step).to eq(1)
    expect(user.body_measurement).to be_nil
  end

  it "keeps typed feet on step 0 when the birthday is invalid" do
    patch onboarding_path, params: {
      user_profile: { gender: "female", birthday: "not-a-date" },
      body_measurement: { measurement_system: "imperial", height_ft: "5" }
    }

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Use YYYY-MM-DD format")
    html = Nokogiri::HTML(response.body)
    expect(html.at_css("#height_ft")["value"]).to eq("5")
    expect(user.reload.onboarding_step).to eq(0)
    expect(user.body_measurement).to be_nil
  end

  it "imports a custom item on step 3 and skips a blank one" do
    catalog_id = Options.fetch(:starter_catalog).first[:id]
    user.update!(onboarding_step: 2)
    patch onboarding_path, params: { catalog_ids: [ catalog_id ] }
    expect(user.reload.onboarding_step).to eq(3)

    patch onboarding_path, params: {
      reviewed_items: { "0" => { id: catalog_id, name: "Renamed Tee" } },
      custom_items: {
        "0" => { name: "Linen Shirt", category: "top", color: "white", formality: "casual" },
        "1" => { name: "", category: "bottom" }
      }
    }

    expect(response).to redirect_to(onboarding_path)
    expect(user.reload.onboarding_step).to eq(4)
    expect(user.garments.pluck(:name)).to contain_exactly("Linen Shirt", "Renamed Tee")
  end

  it "shows a validation message on step 3 when no items are selected" do
    user.update!(onboarding_step: 3)

    patch onboarding_path, params: { reviewed_items: {}, custom_items: {} }

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Add at least one item to continue.")
    expect(user.reload.onboarding_step).to eq(3)
  end

  it "moves back one step" do
    user.update!(onboarding_step: 2)

    post back_onboarding_path

    expect(response).to redirect_to(onboarding_path)
    expect(user.reload.onboarding_step).to eq(1)
  end

  it "completes onboarding on step 5" do
    user.update!(onboarding_step: 5)

    patch onboarding_path

    expect(response).to redirect_to(wardrobe_path)
    expect(flash[:notice]).to eq("Welcome to your wardrobe!")
    follow_redirect!
    expect(Nokogiri::HTML5(response.body).at_css("#flash [role=status]").text).to include("Welcome to your wardrobe!")
    expect(user.reload.onboarding_completed_at).to be_present
    expect(user.onboarding_step).to eq(5)
  end
  it "uses American spelling for the style step headings" do
    user.update!(onboarding_step: 1)

    get onboarding_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Favorite brands")
    expect(response.body).to include("Color palette")
    expect(response.body).not_to include("Favourite")
  end

  # Regression & feature coverage for issue #50
  it "pluralizes category headings properly on step 2 without SHOESS or OUTERWEARS" do
    user.update!(onboarding_step: 2)

    get onboarding_path

    expect(response).to have_http_status(:ok)
    expect(response.body).not_to match(/>\s*(SHOESS|OUTERWEARS)\s*</i)
    expect(response.body).to include("Shoes")
    expect(response.body).to include("Outerwear")
    expect(response.body).to include("Add your own items")
  end

  describe "closet add panel on step 2" do
    before { user.update!(onboarding_step: 2) }

    def closet_doc
      Nokogiri::HTML5(response.body)
    end

    def intake_panel(tab)
      closet_doc.at_css(%([data-shared--tabs-target="panel"][data-tab="#{tab}"]))
    end

    it "leaves the add panel closed on Search" do
      get onboarding_path

      expect(response.body).not_to match(/<details\b[^>]*\sopen[\s>]/)
      expect(response.body).to include('data-shared--tabs-index-value="0"')
      expect(closet_doc.at_css('button[data-tab="search"]')["aria-selected"]).to eq("true")
      expect(intake_panel("search")["hidden"]).to be_nil
      %w[manual photo receipt].each do |tab|
        expect(intake_panel(tab)["hidden"]).not_to be_nil
      end
    end

    it "opens the Photo tab from intake=photo" do
      get onboarding_path(intake: "photo")

      expect(response.body).to match(/<details\b[^>]*\sopen[\s>]/)
      expect(response.body).to include('data-shared--tabs-index-value="2"')
      expect(closet_doc.at_css('button[data-tab="photo"]')["aria-selected"]).to eq("true")
      expect(closet_doc.at_css('button[data-tab="search"]')["aria-selected"]).to eq("false")
      expect(intake_panel("photo")["hidden"]).to be_nil
      %w[search manual receipt].each do |tab|
        expect(intake_panel(tab)["hidden"]).not_to be_nil
      end
    end

    it "opens the Receipt tab from intake=receipt" do
      get onboarding_path(intake: "receipt")

      expect(response.body).to match(/<details\b[^>]*\sopen[\s>]/)
      expect(response.body).to include('data-shared--tabs-index-value="3"')
      expect(closet_doc.at_css('button[data-tab="receipt"]')["aria-selected"]).to eq("true")
      expect(intake_panel("receipt")["hidden"]).to be_nil
      %w[search manual photo].each do |tab|
        expect(intake_panel(tab)["hidden"]).not_to be_nil
      end
    end

    it "opens the panel on Search when intake is not a tab" do
      get onboarding_path(intake: "library")

      expect(response.body).to match(/<details\b[^>]*\sopen[\s>]/)
      expect(response.body).to include('data-shared--tabs-index-value="0"')
      expect(closet_doc.at_css('button[data-tab="search"]')["aria-selected"]).to eq("true")
      expect(intake_panel("search")["hidden"]).to be_nil
      %w[manual photo receipt].each do |tab|
        expect(intake_panel(tab)["hidden"]).not_to be_nil
      end
    end

    it "uses the next index for Receipt when photo intake is off" do
      allow(Feature).to receive(:enabled?).and_call_original
      allow(Feature).to receive(:enabled?).with(:photo_intake).and_return(false)

      get onboarding_path(intake: "receipt")

      expect(response.body).to match(/<details\b[^>]*\sopen[\s>]/)
      expect(response.body).to include('data-shared--tabs-index-value="2"')
      expect(response.body).not_to include(">Photo</button>")
      expect(closet_doc.at_css('button[data-tab="receipt"]')["aria-selected"]).to eq("true")
      expect(intake_panel("receipt")["hidden"]).to be_nil
      expect(intake_panel("photo")).to be_nil
      %w[search manual].each do |tab|
        expect(intake_panel(tab)["hidden"]).not_to be_nil
      end
    end
  end

  it "labels the closet panel Expand while closed and Collapse in the open markup" do
    user.update!(onboarding_step: 2)

    get onboarding_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Add your own items")
    closed = closet_panel(response.body)
    expect(closed["class"].split).to include("group")
    expect(closed.key?("open")).to be(false)
    expect(summary_span(closed, "Expand")["class"].split).to eq(
      %w[text-xs font-normal text-[var(--muted)] group-open:hidden]
    )
    expect(summary_span(closed, "Collapse")["class"].split).to eq(
      %w[hidden group-open:inline text-xs font-normal text-[var(--muted)]]
    )

    get onboarding_path(intake: 1)

    expect(response).to have_http_status(:ok)
    expect(closet_panel(response.body).key?("open")).to be(true)
  end

  it "allows adding a manual garment during onboarding and continuing past step 3 without starter catalog items" do
    user.update!(onboarding_step: 2)

    post garments_path, params: {
      garment: { name: "Navy Linen Blazer", category: "outerwear", color_primary: "navy" },
      generate_image: "0"
    }
    expect(response).to redirect_to(onboarding_path)
    expect(user.garments.reload.pluck(:name)).to include("Navy Linen Blazer")

    # Advance from step 2 with no starter catalog selections
    patch onboarding_path, params: {}
    expect(response).to redirect_to(onboarding_path)
    expect(user.reload.onboarding_step).to eq(3)

    # Step 3 shows the already-added garment and allows building the wardrobe
    get onboarding_path
    expect(response.body).to include("Navy Linen Blazer")

    patch onboarding_path, params: { reviewed_items: {}, custom_items: {} }
    expect(response).to redirect_to(onboarding_path)
    expect(request.path).to eq(onboarding_path)
    expect(request.request_method).to eq("PATCH")
    expect(user.reload.onboarding_step).to eq(4)
    expect(user.garments.find_by!(name: "Navy Linen Blazer")).to have_attributes(
      color_primary: "navy", formality: "casual", seasonality: "all_season"
    )
  end

  describe "step 4 selfie upload" do
    it "enqueues an avatar from an uploaded selfie" do
      user.update!(onboarding_step: 4)
      file = Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/outfit.jpg"), "image/jpeg")

      expect { patch onboarding_path, params: { selfie: file } }
        .to have_enqueued_job(Avatars::GenerateAvatarJob).with(user.profile.id)

      expect(response).to redirect_to(onboarding_path)
      expect(user.reload.onboarding_step).to eq(5)
      expect(user.profile.pending_selfie).to be_attached
    end

    it "stays on step 4 when the selfie is not an image" do
      user.update!(onboarding_step: 4)
      file = Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/not_an_image.txt"), "text/plain")

      expect { patch onboarding_path, params: { selfie: file } }
        .not_to have_enqueued_job(Avatars::GenerateAvatarJob)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Please upload a JPEG, PNG, WebP or HEIC image")
      expect(user.reload.onboarding_step).to eq(4)
    end
  end

  it "sends an unknown step back to onboarding" do
    user.update!(onboarding_step: 9)

    patch onboarding_path

    expect(response).to redirect_to(onboarding_path)
    expect(user.reload.onboarding_step).to eq(9)
  end

  describe "step 4 with saved face photos" do
    around { |example| with_env("FEATURE_AVATAR" => "true") { example.run } }

    def save_face_photo
      user.profile.face_references.attach(
        io: File.open(Rails.root.join("spec/fixtures/files/outfit.jpg")),
        filename: "face.jpg", content_type: "image/jpeg"
      )
    end

    it "continues from saved face photos without another upload" do
      user.update!(onboarding_step: 4)
      save_face_photo

      get onboarding_path
      expect(response.body).to include("photos of you already saved")
      expect(response.body).not_to include("Choose a selfie to continue with upload")
      expect(response.body).not_to include("Upload a selfie")

      expect { patch onboarding_path }.to have_enqueued_job(Avatars::GenerateAvatarJob).with(user.profile.id)
      expect(response).to redirect_to(onboarding_path)
      expect(user.reload.onboarding_step).to eq(5)
      expect(user.profile.avatar_status).to eq("pending")
      expect(user.profile.pending_selfie).not_to be_attached
    end

    it "does not generate an avatar when the photo step is skipped" do
      user.update!(onboarding_step: 4)
      save_face_photo

      expect { patch onboarding_path, params: { skip: "1" } }.not_to have_enqueued_job(Avatars::GenerateAvatarJob)
      expect(user.reload.onboarding_step).to eq(5)
      expect(user.profile.avatar_status).not_to eq("pending")
    end

    it "does not start a second generation when one is already running" do
      user.update!(onboarding_step: 4)
      user.profile.update!(avatar_status: "pending")
      save_face_photo

      expect { patch onboarding_path }.not_to have_enqueued_job(Avatars::GenerateAvatarJob)
      expect(user.reload.onboarding_step).to eq(5)
    end
  end

  describe "first week of outfits" do
    include ActiveSupport::Testing::TimeHelpers

    let(:zone) { ActiveSupport::TimeZone["America/New_York"] }
    let(:monday) { Date.new(2026, 12, 14) }
    let(:range) { "December 14\u201320" }
    let(:streaming) { "We're putting together 7 looks for #{range}. Explanations stream in as they're ready." }
    let(:demo_types) { %w[work_meeting work_meeting gym work_meeting date_night casual none] }

    def week_intro_text
      Nokogiri::HTML(response.body).at("#onboarding_week_intro").text
    end

    around { |example| travel_to(zone.parse("2026-12-14 10:00")) { example.run } }

    it "replaces a past week with the current demo week and does not generate twice" do
      user.update!(onboarding_step: 5)
      old = create(:week_plan, user:, week_start: Date.new(2026, 11, 30), source: "demo")
      old.update_columns(created_at: zone.parse("2026-11-30 10:00"))

      expect { get onboarding_path }.to have_enqueued_job(Planner::ExplainOutfitJob).exactly(7).times

      plan = user.week_plans.find_by!(week_start: monday)
      expect(plan.outfit_recommendations.order(:date).pluck(:event_type)).to eq(demo_types)
      expect(response.body).to include(range, "Work meeting", "Gym", "Date night", "December 16")
      expect(response.body).not_to include("November 30")
      expect(week_intro_text).to eq(streaming)

      expect { get onboarding_path }.not_to have_enqueued_job(Planner::ExplainOutfitJob)
    end

    it "keeps the week step 3 just generated when step 6 opens the same day" do
      user.update!(onboarding_step: 3)

      expect {
        patch onboarding_path, params: {
          custom_items: { "0" => { name: "Linen Shirt", category: "top", color: "white", formality: "casual" } }
        }
      }.to have_enqueued_job(Planner::ExplainOutfitJob).exactly(7).times

      expect(user.reload.onboarding_step).to eq(4)
      user.update!(onboarding_step: 5)

      expect { get onboarding_path }.not_to have_enqueued_job(Planner::ExplainOutfitJob)
      expect(response.body).to include(range)
      expect(user.week_plans.find_by!(week_start: monday).outfit_recommendations.count).to eq(7)
    end

    it "says the week is ready once explanations are saved, including a failed one" do
      user.update!(onboarding_step: 5)
      plan = create(:week_plan, user:, week_start: monday, source: "demo")
      demo_types.each_with_index do |event_type, offset|
        create(:outfit_recommendation, week_plan: plan, date: monday + offset, event_type:,
               explanation: offset == 6 ? nil : "A finished look.",
               explanation_status: offset == 6 ? "failed" : "ready")
      end

      get onboarding_path

      expect(week_intro_text).to eq("Your looks for #{range} are ready.")
      expect(week_intro_text).not_to include("Explanations stream in")
    end

    it "keeps the streaming sentence while an explanation is still pending" do
      user.update!(onboarding_step: 5)
      plan = create(:week_plan, user:, week_start: monday, source: "demo")
      demo_types.each_with_index do |event_type, offset|
        create(:outfit_recommendation, week_plan: plan, date: monday + offset, event_type:,
               explanation: offset == 2 ? nil : "A finished look.",
               explanation_status: offset == 2 ? "pending" : "ready")
      end

      get onboarding_path

      expect(week_intro_text).to eq(streaming)
    end

    it "shows the missing-slot banner without praising an outerwear-only outfit" do
      user.update!(onboarding_step: 5)
      plan = create(:week_plan, user:, week_start: monday, source: "demo")
      jacket = create(:garment, :outerwear, user:, name: "Nehru Jacket")
      rec = create(:outfit_recommendation, week_plan: plan, date: monday, event_type: "work_meeting",
                   outerwear: jacket, explanation: "The Nehru jacket is perfect for the meeting.",
                   explanation_status: "ready")

      get onboarding_path

      expect(rec.reload.explanation).to include("perfect for the meeting")
      expect(response.body).to include("Missing top and bottom")
      expect(response.body).to include("add to wardrobe")
      expect(response.body).not_to include("perfect for the meeting")
    end

    it "does not replace a Google calendar week with the demo schedule" do
      user.update!(onboarding_step: 5)
      current = create(:week_plan, user:, week_start: monday, source: "google")
      current.update_columns(created_at: zone.parse("2026-12-13 10:00"))
      top = create(:garment, :top, user:, name: "Calendar Oxford", formality: "business")
      bottom = create(:garment, :bottom, user:, formality: "business")
      create(:outfit_recommendation, week_plan: current, date: monday, event_type: "date_night",
             top:, bottom:, explanation: "Calendar look.", explanation_status: "ready")
      old = create(:week_plan, user:, week_start: Date.new(2026, 11, 30), source: "demo")
      old.update_columns(created_at: zone.parse("2026-12-14 09:00"))

      expect { get onboarding_path }.not_to have_enqueued_job(Planner::ExplainOutfitJob)

      expect(current.reload.source).to eq("google")
      expect(response.body).to include("Calendar look.", range)
      expect(response.body).not_to include("November 30")
    end
  end

  def closet_panel(body)
    Nokogiri::HTML5(body).css("details").find { |node| node.at_css("summary")&.text&.include?("Add your own items") }
  end

  def summary_span(details, text)
    details.at_css("summary").css("span").find { |span| span.text == text }
  end

  # Issue #161: correct saved garments on the review step, not on the unfinished edit page.
  describe "step 3 saved garment edits" do
    def select_white_tee
      user.update!(onboarding_step: 2)
      patch onboarding_path, params: { catalog_ids: [ "cat-white-tee" ] }
      expect(user.reload.onboarding_step).to eq(3)
    end

    def review_row(garment)
      Nokogiri::HTML5(response.body).at_css("#garment_#{garment.id}")
    end

    it "renders saved garments as fields on the review form" do
      select_white_tee
      garment = create(:garment, user: user, name: "Sunglasses", category: "accessory",
        color_primary: "black", size: "OS", formality: "casual", seasonality: "all_season")

      get onboarding_path

      expect(response).to have_http_status(:ok)
      html = Nokogiri::HTML5(response.body)
      expect(html.at_css("label[for='existing_garment_#{garment.id}_color']").text).to eq("Color for Sunglasses")
      expect(html.at_css("label[for='reviewed_item_0_color']").text).to eq("Color for White T-shirt")

      row = review_row(garment)
      expect(row.ancestors("form")).to be_empty
      expect(row.at_css(".badge").text).to eq("Accessory")
      expect(row.css("select[name*='[category]']")).to be_empty
      expect(row.at_css("label[for$='_formality']").xpath("./text()").text.strip).to eq("Formality")
      expect(row.at_css("label[for$='_formality'] .sr-only").text).to eq(" for Sunglasses")
      expect(row.at_css("label[for$='_seasonality']").xpath("./text()").text.strip).to eq("Season")
      expect(row.at_css("form.button_to button")["aria-label"]).to eq("Remove Sunglasses")
      expect(row.at_css("form.button_to button").text.strip).to eq("Remove")

      %w[name color size formality seasonality].each do |field|
        control = row.at_css("[name='existing_garments[#{garment.id}][#{field}]']")
        expect(control["form"]).to eq("wardrobe-review")
      end
      expect(row.at_css("input[name$='[name]']")["value"]).to eq("Sunglasses")
      expect(row.at_css("input[name$='[color]']")["value"]).to eq("black")
      expect(row.at_css("input[name$='[size]']")["value"]).to eq("OS")
      expect(row.at_css("select[name$='[formality]'] option[selected]")["value"]).to eq("casual")
      expect(row.at_css("select[name$='[seasonality]'] option[selected]")["value"]).to eq("all_season")

      starter = html.at_css("#review-rows")
      expect(starter.at_css("label[for='reviewed_item_0_formality']").xpath("./text()").text.strip).to eq("Formality")
      expect(starter.at_css("label[for='reviewed_item_0_seasonality']").xpath("./text()").text.strip).to eq("Season")

      template = html.at_css("template")
      expect(template.at_css("input[name='custom_items[__IDX__][name]']")["placeholder"]).to eq("Item name")
      expect(template.at_css("label[for='custom_item___IDX___color']").text).to eq("Color for custom item __IDX__")
      expect(template.at_css("button")["aria-label"]).to eq("Remove custom item __IDX__")
    end

    it "keeps a blank formality and season from being replaced by the first option" do
      user.update!(onboarding_step: 3)
      garment = create(:garment, user: user, name: "Sunglasses", formality: nil, seasonality: nil, color_primary: "black", size: "OS")

      get onboarding_path

      row = review_row(garment)
      expect(row.at_css("select[name$='[formality]'] option[selected]")["value"]).to eq("")
      expect(row.at_css("select[name$='[seasonality]'] option[selected]")["value"]).to eq("")

      patch onboarding_path, params: {
        existing_garments: {
          garment.id => { name: "Sunglasses", color: "", size: "", formality: "", seasonality: "" }
        }
      }

      expect(response).to redirect_to(onboarding_path)
      expect(user.reload.onboarding_step).to eq(4)
      expect(garment.reload).to have_attributes(name: "Sunglasses", color_primary: nil, size: nil, formality: nil, seasonality: nil)
    end

    it "saves owned garment corrections before the wardrobe is built" do
      user.update!(onboarding_step: 3)
      garment = create(:garment, user: user, name: "Sunglasses", category: "accessory",
        color_primary: "black", size: "OS", formality: "casual", seasonality: "all_season")
      untouched = create(:garment, user: user, name: "Beanie", color_primary: "gray", formality: "casual")

      patch onboarding_path, params: {
        existing_garments: {
          garment.id => { name: "Navy Sunglasses", color: "Navy", size: "L", formality: "formal", seasonality: "hot" }
        }
      }

      expect(response).to redirect_to(onboarding_path)
      expect(request.path).to eq(onboarding_path)
      expect(request.request_method).to eq("PATCH")
      expect(user.reload.onboarding_step).to eq(4)
      expect(garment.reload).to have_attributes(
        name: "Navy Sunglasses", color_primary: "navy", size: "L", formality: "formal", seasonality: "hot"
      )
      expect(untouched.reload).to have_attributes(name: "Beanie", color_primary: "gray", formality: "casual")
    end

    it "does not import starters or save when a corrected name is blank" do
      select_white_tee
      garment = create(:garment, user: user, name: "Sunglasses", color_primary: "black", formality: "casual")

      expect {
        patch onboarding_path, params: {
          existing_garments: {
            garment.id => { name: "", color: "Navy", size: "L", formality: "formal", seasonality: "hot" }
          },
          reviewed_items: { "0" => { id: "cat-white-tee", name: "White T-shirt", color: "white", formality: "casual" } }
        }
      }.not_to change(Garment, :count)

      expect(response).to have_http_status(:ok)
      expect(user.reload.onboarding_step).to eq(3)
      expect(garment.reload).to have_attributes(name: "Sunglasses", color_primary: "black")
      row = review_row(garment)
      expect(row.at_css("input[name$='[name]']")["value"].to_s).to eq("")
      expect(row.at_css("input[name$='[color]']")["value"]).to eq("navy")
      expect(row.text).to include("Name can't be blank")
      expect(user.garments.pluck(:name)).not_to include("White T-shirt")
    end

    it "re-renders the review step when formality is not allowed" do
      user.update!(onboarding_step: 3)
      garment = create(:garment, user: user, name: "Sunglasses", color_primary: "black", formality: "casual", seasonality: "all_season")

      patch onboarding_path, params: {
        existing_garments: {
          garment.id => { name: "Renamed", color: "Navy", size: "L", formality: "black_tie", seasonality: "cold" }
        }
      }

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Review your wardrobe")
      expect(user.reload.onboarding_step).to eq(3)
      expect(garment.reload).to have_attributes(name: "Sunglasses", color_primary: "black", formality: "casual", seasonality: "all_season")
      row = review_row(garment)
      expect(row.at_css("select[name$='[formality]'] option[selected]")["value"]).to eq("black_tie")
      expect(row.text).to include("Formality is not included in the list")
    end

    it "returns 404 for another user's garment and saves nothing" do
      user.update!(onboarding_step: 3)
      mine = create(:garment, user: user, name: "Sunglasses", color_primary: "black", formality: "casual")
      foreign = create(:garment, name: "Foreign Coat", color_primary: "red", formality: "casual")

      patch onboarding_path, params: {
        existing_garments: {
          mine.id => { name: "Changed", color: "navy", size: "L", formality: "formal", seasonality: "hot" },
          foreign.id => { name: "Stolen", color: "green", size: "M", formality: "formal", seasonality: "cold" }
        }
      }

      expect(response).to have_http_status(:not_found)
      expect(user.reload.onboarding_step).to eq(3)
      expect(mine.reload).to have_attributes(name: "Sunglasses", color_primary: "black", formality: "casual")
      expect(foreign.reload).to have_attributes(name: "Foreign Coat", color_primary: "red", formality: "casual")
    end
  end
end
