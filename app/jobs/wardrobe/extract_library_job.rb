# frozen_string_literal: true

module Wardrobe
  # Issue #12: read a set of personal photos, keep clothes worn by the user, and collapse repeats into
  # one draft each. Face photos saved on the profile are sent with every picture so the model can tell
  # who the user is. The uploaded library is deleted once the draft images finish, same as a single photo.
  class ExtractLibraryJob < ApplicationJob
    include IntakeBatchJobSupport

    queue_as :ai_text

    limits_concurrency key: ->(batch_id) { "intake-batch-#{batch_id}" }, to: 1, duration: 10.minutes

    ANALYZE_FAILED = "We couldn't analyze those photos right now. Please try again."
    PROCESSING_FAILED = ANALYZE_FAILED
    NO_GARMENTS = "We couldn't find clothes you were wearing in those photos."
    ALREADY_OWNED = "Those clothes are already in your wardrobe."
    NO_FACE = "Add a few clear photos of your face, then try again."
    NO_PHOTOS = "Choose photos to upload."
    QUOTA_REACHED = "You've reached today's photo analysis limit. Please try again tomorrow."
    UNREADABLE = "We couldn't read those photos. Please upload JPEG, PNG, WebP or HEIC images."

    MAX_PHOTOS = 12
    STARTED_PROGRESS = 10
    DRAFTS_READY_PROGRESS = 30

    rescue_from(Ai::ContentBlockedError, Ai::DisabledError, PhotoIntake::MalformedResponseError) do |error|
      Rails.logger.info("[Wardrobe::ExtractLibraryJob] batch #{arguments.first}: #{error.class}")
      fail_batch(ANALYZE_FAILED)
    end
    rescue_from(Ai::QuotaExceededError) { fail_batch(QUOTA_REACHED) }
    discard_on ActiveRecord::RecordNotFound

    retry_on Ai::TransientError, wait: :polynomially_longer, attempts: 3 do |job, _error|
      job.send(:fail_batch, ANALYZE_FAILED)
    end

    def perform(batch_id)
      @batch = IntakeBatch.libraries.find(batch_id)
      return if @batch.finished?
      return fail_batch(NO_PHOTOS) unless @batch.source_photos.attached?

      faces = face_images
      return fail_batch(UNREADABLE) if faces.nil?
      return fail_batch(NO_FACE) if faces.empty?

      @batch.mark_processing!(progress: STARTED_PROGRESS)
      collected, checked, skipped, stopped_for_quota = analyze(faces)
      return fail_batch(QUOTA_REACHED) if collected.empty? && stopped_for_quota
      return fail_batch(NO_GARMENTS) if collected.empty?

      unique = PhotoIntake::Dedupe.call(collected, user: @batch.user)
      return fail_batch(ALREADY_OWNED) if unique.empty?

      summary = library_summary(
        checked: checked, total: @batch.source_photos.count, found: unique.size, skipped: skipped
      )
      drafts = create_drafts(unique, summary)
      return if drafts.nil?

      broadcast_batch
      ActiveRecord.after_all_transactions_commit do
        ActiveJob.perform_all_later(drafts.map { Wardrobe::GenerateDraftImageJob.new(_1.id) })
      end
    end

    private

    def batch_partial = "wardrobe/photo_intakes/batch"

    def face_images
      blobs = @batch.user.profile.face_references.blobs.to_a
      return [] if blobs.empty?

      images = blobs.filter_map do |blob|
        blob.open { |file| PhotoIntake::ImagePreparer.call(file.path, max_side: PhotoIntake::BatchAnalyzer::FACE_MAX_SIDE) }
      rescue Media::InvalidImageError, ActiveStorage::FileNotFoundError
        nil
      end
      images.presence
    end

    def analyze(faces)
      blobs = @batch.source_photos.blobs.first(MAX_PHOTOS).to_a
      prompt = PhotoIntake::Prompts.library_extraction(face_count: faces.size)
      result = PhotoIntake::BatchAnalyzer.call(
        blobs: blobs, user: @batch.user, prompt: prompt, images_before: faces,
        on_checked: method(:report_photo_progress)
      )
      [ result.items, result.checked, result.skipped, result.stopped_for_quota ]
    end

    def library_summary(checked:, total:, found:, skipped:)
      parts = [
        "Checked #{checked} of #{total} photos.",
        "Found #{found} #{'garment'.pluralize(found)}."
      ]
      parts << "#{skipped} had no clothes you were wearing." if skipped.positive?
      parts.join(" ")
    end

    def create_drafts(items, summary)
      @batch.with_lock do
        next nil if @batch.finished?

        drafts = items.each_with_index.map do |attrs, index|
          @batch.garment_drafts.create!(user: @batch.user, attrs: attrs, position: index, status: "pending")
        end
        @batch.update!(status: "ready", progress: DRAFTS_READY_PROGRESS, error: nil, extracted_text_preview: summary)
        drafts
      end
    end
  end
end
