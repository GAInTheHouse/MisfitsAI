# frozen_string_literal: true

module Wardrobe
  # Photo AI (design doc 6.6): upload an outfit photo, then review the detected garments.
  # Views render inside the "photo_intake" Turbo Frame of the wardrobe page (and stand alone without JS).
  class PhotoIntakesController < ApplicationController
    MAX_BYTES = 15.megabytes
    MAX_PHOTOS = 30
    EMPTY = "Uploaded file is empty"
    TOO_LARGE = "Image too large"
    TOO_MANY = "Choose up to #{MAX_PHOTOS} photos at a time."
    NOT_AN_IMAGE = "Please upload a JPEG, PNG, WebP or HEIC image"
    MISSING = "Choose a photo to upload"

    before_action :require_feature!
    before_action :set_batch, only: :show

    def new; end

    def create
      uploads = Array(params[:photo]).select { |file| file.respond_to?(:read) && file.respond_to?(:size) }
      error = upload_error(uploads)
      return render_new_error(error) if error

      batch = current_user.intake_batches.create!(kind: "photo", status: "processing")
      begin
        uploads.each do |file|
          file.rewind
          batch.source_photos.attach(file)
        end
        ExtractGarmentsJob.perform_later(batch.id)
      rescue StandardError
        discard_batch(batch)
        raise
      end
      redirect_to wardrobe_photo_intake_path(batch)
    end

    def show; end

    private

    def require_feature!
      head :not_found unless Feature.enabled?(:photo_intake)
    end

    def set_batch
      @batch = current_user.intake_batches.photos.find(params[:id])
    end

    # Checks each upload by size and by its bytes (magic number), never by its name or Content-Type.
    # A bad file rejects the whole set before anything is saved.
    def upload_error(uploads)
      return MISSING if uploads.empty?
      return TOO_MANY if uploads.size > MAX_PHOTOS

      uploads.each do |file|
        return EMPTY if file.size.zero?
        return TOO_LARGE if file.size > MAX_BYTES

        Media::ImageNormalizer.sniff!(file.read(64.kilobytes).to_s, allowed: PhotoIntake::ImagePreparer::ALLOWED_TYPES)
        file.rewind
      end
      nil
    rescue Media::InvalidImageError
      NOT_AN_IMAGE
    end

    # @failed_form tells the upload partial to paint the alert under Photos of clothes, not the library field.
    def render_new_error(message)
      @error = message
      @failed_form = "outfit"
      render :new, status: :unprocessable_entity
    end

    def discard_batch(batch)
      batch.source_photos.purge if batch.source_photos.attached?
      batch.destroy
    rescue StandardError => e
      Rails.logger.error("[Wardrobe::PhotoIntakesController] cleanup of batch #{batch.id} failed: #{e.class}")
    end
  end
end
