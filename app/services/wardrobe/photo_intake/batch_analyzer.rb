# frozen_string_literal: true

module Wardrobe
  module PhotoIntake
    # Reads several photos with overlapping vision calls. The cap matches the development database pool
    # (RAILS_MAX_THREADS, default 3): each call checks out its own connection, and the job releases its
    # connection before the calls start.
    class BatchAnalyzer
      CONCURRENCY = 3
      FACE_MAX_SIDE = 768
      PHOTO_MAX_SIDE = 1024

      Result = Data.define(:items, :checked, :skipped, :stopped_for_quota)

      def self.call(blobs:, user:, prompt:, images_before: [], photo_max_side: PHOTO_MAX_SIDE, on_checked: nil)
        new(blobs:, user:, prompt:, images_before:, photo_max_side:, on_checked:).call
      end

      def initialize(blobs:, user:, prompt:, images_before:, photo_max_side:, on_checked:)
        @blobs = blobs
        @user = user
        @prompt = prompt
        @images_before = images_before
        @photo_max_side = photo_max_side
        @on_checked = on_checked
        @mutex = Mutex.new
        @remaining = blobs.dup
        @items = []
        @checked = 0
        @skipped = 0
        @stopped_for_quota = false
      end

      def call
        return Result.new(items: [], checked: 0, skipped: 0, stopped_for_quota: false) if @blobs.empty?

        # A surrounding test transaction holds the batch row. Other connections would wait on that lock
        # and could not see the uncommitted user, so read one photo at a time on this connection.
        if ActiveRecord::Base.connection.transaction_open?
          @blobs.each { |blob| break if @stopped_for_quota; read_one(blob) }
        else
          concurrent
        end

        Result.new(items: @items, checked: @checked, skipped: @skipped, stopped_for_quota: @stopped_for_quota)
      end

      private

      def concurrent
        ActiveRecord::Base.connection_pool.release_connection
        threads = Array.new([ CONCURRENCY, @blobs.size ].min) { Thread.new { worker } }
        threads.each(&:join)
        failure = threads.filter_map { |thread| thread[:unexpected_error] }.first
        raise failure if failure
      end

      def worker
        Rails.application.executor.wrap do
          while (blob = next_blob)
            ActiveRecord::Base.connection_pool.with_connection { read_one(blob) }
          end
        end
      rescue StandardError => e
        Thread.current[:unexpected_error] = e
      end

      def next_blob
        @mutex.synchronize do
          return nil if @stopped_for_quota

          @remaining.shift
        end
      end

      def read_one(blob)
        photo = blob.open { |file| ImagePreparer.call(file.path, max_side: @photo_max_side) }
        response = Ai::Client.current.generate_json(
          kind: :garment_extraction, prompt: @prompt, schema: Prompts::GARMENT_SCHEMA,
          images: @images_before + [ photo ], user: @user
        )
        found = Mapper.call(response).map { |attrs| attrs.merge("source_blob_id" => blob.id) }
        finish_one(found)
      rescue Ai::QuotaExceededError
        @mutex.synchronize { @stopped_for_quota = true }
      rescue Media::InvalidImageError, ActiveStorage::FileNotFoundError, MalformedResponseError
        finish_one([])
      end

      def finish_one(found)
        @mutex.synchronize do
          @checked += 1
          if found.empty?
            @skipped += 1
          else
            @items.concat(found)
          end
          @on_checked&.call(@checked, @blobs.size)
        end
      end
    end
  end
end
