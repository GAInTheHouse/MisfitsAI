# frozen_string_literal: true

module Avatars
  class GenerateAvatarJob < ApplicationJob
    include ImageCallPacing

    queue_as :ai_images

    rescue_from(StandardError) do |error|
      Rails.logger.error("[Avatars::GenerateAvatarJob] #{error.class}: #{error.message}")
      profile = UserProfile.find_by(id: arguments.first)
      if profile && profile.avatar_status != "ready"
        profile.update!(avatar_status: "failed", avatar_error: "Avatar generation failed. Please try another photo.")
        broadcast_avatar(profile)
      end
    end

    def perform(profile_id)
      profile = UserProfile.find(profile_id)
      if profile.avatar_status == "ready" && profile.avatar.attached?
        broadcast_avatar(profile)
        return
      end
      if defer_image_call?
        @keep_pending_selfie = true
        return
      end

      user = profile.user
      context = Profiles.for(user)
      images = reference_images(profile)
      # Gemini draws from the photos themselves. An Imagen portrait model has no place for those bytes,
      # so that model still gets a written description and no images.
      if portrait_takes_photos?
        prompt = Avatars::PromptBuilder.portrait(description: nil, context: context, reference_photos: images.any?)
        result = Ai::Client.current.generate_image(
          kind: :avatar_portrait, prompt: prompt, aspect_ratio: "1:1", user: user, images: images
        )
      else
        prompt = Avatars::PromptBuilder.portrait(description: describe_face(images, user), context: context)
        result = Ai::Client.current.generate_image(kind: :avatar_portrait, prompt: prompt, aspect_ratio: "1:1", user: user)
      end
      jpeg   = Media::ImageNormalizer.to_square_jpeg(result.bytes, size: 512)

      profile.avatar.attach(io: StringIO.new(jpeg), filename: "avatar.jpg", content_type: "image/jpeg")
      profile.update!(avatar_status: "ready", avatar_error: nil)
      broadcast_avatar(profile)
    ensure
      purge_selfie(profile) unless @keep_pending_selfie
    end

    private

    # Saved face photos when the profile has any; otherwise the one temporary selfie.
    def reference_images(profile)
      blobs = if profile.face_references.attached?
        profile.face_references.attachments.order(:id).filter_map(&:blob)
      elsif profile.pending_selfie.attached?
        [ profile.pending_selfie.blob ]
      else
        []
      end
      blobs.filter_map { |blob| jpeg_image(blob) }
    end

    def jpeg_image(blob)
      Ai::Image.new(bytes: Media::ImageNormalizer.to_jpeg(blob.download), mime_type: "image/jpeg")
    rescue Media::InvalidImageError, ActiveStorage::FileNotFoundError
      nil
    end

    def portrait_takes_photos?
      ENV.fetch("AVATAR_IMAGE_MODEL", "gemini-2.5-flash-image").start_with?("gemini-")
    end

    def describe_face(images, user)
      return if images.empty?

      Ai::Client.current.generate_text(
        kind: :selfie_description, prompt: Avatars::Prompts::SELFIE, images: images,
        temperature: 0.25, max_output_tokens: 4096, user: user
      )
    rescue StandardError => e
      Rails.logger.warn("[Avatars::GenerateAvatarJob] selfie description failed: #{e.class}, continuing without it")
      nil
    end

    def broadcast_avatar(profile)
      user = profile.user
      Turbo::StreamsChannel.broadcast_replace_to(
        [ user, :avatar ],
        target: "avatar_section",
        partial: "avatars/avatar_section",
        locals: { profile: profile }
      )

      plan = user.week_plans.order(created_at: :desc).first
      return unless plan

      plan.outfit_recommendations.includes(:week_plan, :top, :bottom, :dress, :outerwear, :shoes).find_each do |rec|
        Turbo::StreamsChannel.broadcast_replace_to(
          [ user, :planner ],
          target: ActionView::RecordIdentifier.dom_id(rec),
          partial: "outfits/day_card",
          locals: { rec: rec }
        )
      end
    end

    def purge_selfie(profile)
      return unless profile&.pending_selfie&.attached?

      profile.pending_selfie.purge
    rescue StandardError => e
      Rails.logger.warn("[Avatars::GenerateAvatarJob] selfie purge failed: #{e.class}")
    end
  end
end
