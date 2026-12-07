# frozen_string_literal: true

module Profiles
  # The few confirmed photos of the user's own face (issue #88). These stay on the profile until the user
  # removes them. They are not the illustrated avatar, and they are not the temporary selfie that avatar
  # generation deletes.
  class FaceReferences
    LIMIT = 4

    Result = Data.define(:added, :error, :truncated) do
      def notice
        return if added.zero?

        text = "Added #{added} #{'photo'.pluralize(added)} of your face."
        return text unless truncated

        "#{text} Extra photos were not saved because you can keep #{LIMIT}."
      end
    end

    MISSING = "Choose a photo of your face"
    FULL = "You can keep up to #{LIMIT} photos of your face. Remove one to add another."

    def self.add(profile, files)
      new(profile).add(files)
    end

    def self.remove!(profile, attachment_id)
      profile.face_references.attachments.find(attachment_id).purge
    end

    def initialize(profile)
      @profile = profile
    end

    def add(files)
      uploads = Array(files).select { |file| file.respond_to?(:read) && file.respond_to?(:size) }
      return Result.new(added: 0, error: MISSING, truncated: false) if uploads.empty?

      uploads.each do |file|
        check = Avatars::SelfieUpload.accept(file)
        return Result.new(added: 0, error: check.error, truncated: false) unless check.ok
      end

      room = LIMIT - @profile.face_references.attachments.count
      return Result.new(added: 0, error: FULL, truncated: false) if room <= 0

      kept = uploads.first(room)
      kept.each do |file|
        file.rewind
        @profile.face_references.attach(file)
      end

      Result.new(added: kept.size, error: nil, truncated: uploads.size > kept.size)
    end
  end
end
