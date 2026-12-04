# frozen_string_literal: true

require "rails_helper"

RSpec.describe Profiles::FaceReferences do
  let(:profile) { create(:user, :onboarded).profile }

  def upload(name = "outfit.jpg")
    Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/#{name}"), "image/jpeg")
  end

  describe ".add" do
    it "saves a jpeg of the user's face" do
      result = described_class.add(profile, [ upload ])

      expect(result).to have_attributes(added: 1, error: nil, truncated: false)
      expect(result.notice).to eq("Added 1 photo of your face.")
      expect(profile.face_references.attachments.count).to eq(1)
    end

    it "rejects a missing file" do
      result = described_class.add(profile, nil)

      expect(result).to have_attributes(added: 0, error: "Choose a photo of your face")
      expect(profile.face_references).not_to be_attached
    end

    it "rejects a non-image and saves nothing" do
      bad = Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/document.pdf"), "application/pdf")
      result = described_class.add(profile, [ upload, bad ])

      expect(result.added).to eq(0)
      expect(result.error).to eq("Please upload a JPEG, PNG, WebP or HEIC image")
      expect(profile.face_references).not_to be_attached
    end

    it "stops at 4 photos and reports the ones it could not keep" do
      3.times { described_class.add(profile, [ upload("garment.jpg") ]) }
      result = described_class.add(profile, [ upload, upload("blank.jpg"), upload("receipt.jpg") ])

      expect(result).to have_attributes(added: 1, truncated: true, error: nil)
      expect(result.notice).to include("Extra photos were not saved")
      expect(profile.face_references.attachments.count).to eq(4)
    end

    it "refuses another photo once 4 are saved" do
      4.times { described_class.add(profile, [ upload ]) }

      result = described_class.add(profile, [ upload("garment.jpg") ])

      expect(result.added).to eq(0)
      expect(result.error).to eq("You can keep up to 4 photos of your face. Remove one to add another.")
      expect(profile.face_references.attachments.count).to eq(4)
    end
  end

  describe ".remove!" do
    it "deletes one photo and leaves the others and the avatar" do
      described_class.add(profile, [ upload, upload("garment.jpg") ])
      profile.avatar.attach(upload("blank.jpg"))
      gone = profile.face_references.attachments.order(:id).first

      described_class.remove!(profile, gone.id)

      expect(profile.face_references.attachments.reload.map(&:id)).not_to include(gone.id)
      expect(profile.face_references.attachments.count).to eq(1)
      expect(profile.avatar).to be_attached
    end
  end
end
