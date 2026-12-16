# frozen_string_literal: true

module Wardrobe
  # Issue #12: upload the photos the user already has. Extraction keeps clothes worn by the person in
  # their saved face photos, then the existing draft review adds the deduped set to the wardrobe.
  class PhotoLibrariesController < ApplicationController
    MAX_BYTES = 15.megabytes
    MAX_PHOTOS = ExtractLibraryJob::MAX_PHOTOS

    EMPTY = "Choose photos to upload"
    TOO_MANY = "Choose up to #{MAX_PHOTOS} photos at a time."
    TOO_LARGE = "Image too large"
    NOT_AN_IMAGE = "Please upload a JPEG, PNG, WebP or HEIC image"
    NO_FACE = ExtractLibraryJob::NO_FACE

    before_action :require_feature!

    def create
      uploads = Array(params[:photos]).select { |file| file.respond_to?(:read) && file.respond_to?(:size) }
      error = upload_error(uploads)
      return render_error(error) if error

      batch = current_user.intake_batches.create!(kind: "library", status: "processing")
      begin
        uploads.each do |file|
          file.rewind
          batch.source_photos.attach(file)
        end
        ExtractLibraryJob.perform_later(batch.id)
      rescue StandardError
        discard_batch(batch)
        raise
      end
      redirect_to wardrobe_photo_library_path(batch)
    end

    def show
      @batch = current_user.intake_batches.libraries.find(params[:id])
    end

    private

    def require_feature!
      head :not_found unless Feature.enabled?(:photo_intake)
    end

    def upload_error(uploads)
      return EMPTY if uploads.empty?
      return TOO_MANY if uploads.size > MAX_PHOTOS
      return NO_FACE unless current_user.profile.face_references.attached?

      uploads.each do |file|
        return TOO_LARGE if file.size > MAX_BYTES

        Media::ImageNormalizer.sniff!(file.read(64.kilobytes).to_s, allowed: PhotoIntake::ImagePreparer::ALLOWED_TYPES)
        file.rewind
      end
      nil
    rescue Media::InvalidImageError
      NOT_AN_IMAGE
    end

    # @failed_form tells the upload partial to paint the alert under Photos of you wearing clothes, not Photos of clothes.
    def render_error(message)
      @error = message
      @failed_form = "library"
      render "wardrobe/photo_intakes/new", status: :unprocessable_entity
    end

    def discard_batch(batch)
      batch.source_photos.purge if batch.source_photos.attached?
      batch.destroy
    rescue StandardError => e
      Rails.logger.error("[Wardrobe::PhotoLibrariesController] cleanup of batch #{batch.id} failed: #{e.class}")
    end
  end
end
