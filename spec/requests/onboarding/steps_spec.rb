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

  it "treats a step 0 submit without a profile payload as empty attributes" do
    patch onboarding_path, params: {
      body_measurement: { measurement_system: "metric", height_cm: "168" }
    }

    expect(response).to redirect_to(onboarding_path)
    expect(user.reload.onboarding_step).to eq(1)
    expect(user.body_measurement.height_cm).to eq(168)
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
    expect(user.reload.onboarding_completed_at).to be_present
    expect(user.onboarding_step).to eq(5)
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
    expect(user.reload.onboarding_step).to eq(4)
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
end
