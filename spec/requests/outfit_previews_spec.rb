# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Outfit previews", type: :request do
  let(:user) { create(:user, :onboarded) }
  let(:plan) { create(:week_plan, user:) }
  let!(:rec) { create(:outfit_recommendation, week_plan: plan, event_type: "casual") }

  before { sign_in user }

  def attach_ready_avatar
    user.profile.update!(avatar_status: "ready")
    user.profile.avatar.attach(
      io: File.open(Rails.root.join("spec/fixtures/files/garment.jpg")),
      filename: "avatar.jpg",
      content_type: "image/jpeg"
    )
  end

  describe "GET /outfit_previews/:outfit_id" do
    it "renders the on-me frame inside a Turbo frame" do
      get outfit_preview_path(rec), headers: { "Turbo-Frame" => "on_me_#{rec.id}" }

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(%(turbo-frame id="on_me_outfit_recommendation_#{rec.id}"))
      expect(response.body).to include("Upload a selfie")
    end

    it "renders the preview partial for a full-page request" do
      get outfit_preview_path(rec)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Upload a selfie")
      expect(response.body).not_to include("<turbo-frame")
    end
  end

  describe "POST /outfit_previews" do
    it "does not enqueue a preview when the avatar is not ready, and replaces the frame" do
      expect {
        post outfit_previews_path(outfit_id: rec.id), headers: { "Turbo-Frame" => "on_me_#{rec.id}" }
      }.not_to have_enqueued_job(Avatars::OutfitPreviewJob)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(%(turbo-frame id="on_me_outfit_recommendation_#{rec.id}"))
      expect(rec.reload.preview_status).to eq("none")
    end

    it "enqueues a preview once the avatar is ready" do
      attach_ready_avatar

      expect { post outfit_previews_path(outfit_id: rec.id) }
        .to have_enqueued_job(Avatars::OutfitPreviewJob).with(rec.id)

      expect(response).to redirect_to(outfits_path)
      expect(rec.reload.preview_status).to eq("pending")
    end

    it "does not enqueue again when the ready preview still matches" do
      attach_ready_avatar
      checksum = user.profile.avatar.blob.checksum
      rec.update!(preview_status: "ready", preview_cache_key: Digest::SHA256.hexdigest(checksum))

      expect { post outfit_previews_path(outfit_id: rec.id) }
        .not_to have_enqueued_job(Avatars::OutfitPreviewJob)

      expect(rec.reload.preview_status).to eq("ready")
    end

    it "responds with a Turbo Stream replace when the avatar is not ready" do
      post outfit_previews_path(outfit_id: rec.id),
           headers: { "Accept" => "text/vnd.turbo-stream.html" }

      expect(response.media_type).to eq("text/vnd.turbo-stream.html")
      expect(response.body).to include(%(action="replace" target="on_me_#{rec.id}"))
      expect(response.body).to include("Upload a selfie")
    end
  end
end
