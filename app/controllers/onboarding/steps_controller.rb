# frozen_string_literal: true

module Onboarding
  class StepsController < ApplicationController
    skip_before_action :require_onboarding!

    def show
      return redirect_to wardrobe_path if current_user.onboarding_complete?

      @step = current_user.onboarding_step
      render_step(@step)
    end

    def update
      return redirect_to wardrobe_path if current_user.onboarding_complete?
      @step = current_user.onboarding_step

      case @step
      when 0 then handle_step_0
      when 1 then handle_step_1
      when 2 then handle_step_2
      when 3 then handle_step_3
      when 4 then handle_step_4
      when 5 then handle_step_5
      else redirect_to onboarding_path
      end
    end

    def back
      step = [ current_user.onboarding_step - 1, 0 ].max
      current_user.update!(onboarding_step: step)
      redirect_to onboarding_path
    end

    private

    def handle_step_0
      profile = current_user.profile
      profile.assign_attributes(step0_params)
      m_params = measurement_params
      # save! does not run the :onboarding context, so the dress-for check has to happen here.
      if profile.valid?(:onboarding)
        profile.save!
        if measurement_entered?(m_params)
          measurement = current_user.body_measurement || current_user.build_body_measurement
          form = Profiles::MeasurementForm.new(measurement:, params: m_params)
          unless form.save
            @profile = profile
            @measurement_form = form
            render_step(0)
            return
          end
        end
        advance_to(1)
      else
        @profile = profile
        @measurement_form = Profiles::MeasurementForm.new(
          measurement: current_user.body_measurement || BodyMeasurement.new,
          params: m_params
        )
        render_step(0)
      end
    end

    def handle_step_1
      profile = current_user.profile
      profile.assign_attributes(step1_params)
      profile.save!
      advance_to(2)
    end

    def handle_step_2
      session[:onboarding_catalog] = Array(params[:catalog_ids])
      advance_to(3)
    end

    def handle_step_3
      garments = assign_existing_garments
      if existing_garment_edits_invalid?(garments)
        @existing_garments = saved_garments_for_review(garments)
        render_step(3)
        return
      end

      Garment.transaction { garments.each(&:save!) } if garments.any?

      catalog_ids = Array(session[:onboarding_catalog])
      catalog     = ::Options.fetch(:starter_catalog).map(&:stringify_keys).select { |i| catalog_ids.include?(i["id"]) }

      custom_items = params.fetch(:custom_items, {}).values.map do |ci|
        ci.permit(:name, :category, :color, :size, :formality, :seasonality).to_h
      end

      reviewed = params.fetch(:reviewed_items, {}).values.map do |ri|
        ri.permit(:id, :name, :color, :size, :formality, :seasonality).to_h
      end

      items = build_items(catalog, reviewed, custom_items)

      if items.empty? && current_user.garments.none?
        flash.now[:alert] = "Add at least one item to continue."
        @step = 3
        render_step(3)
        return
      end

      Wardrobe::StarterImport.call(user: current_user, items: items) if items.any?
      plan = Planner::WeekPlanner.ensure_week!(user: current_user)
      Planner::WeekPlanner.apply_demo_week!(plan)
      Planner::WeekPlanner.generate!(user: current_user, week_plan: plan)

      advance_to(4)
    end

    def handle_step_4
      return advance_to(5) if params[:skip].present?

      profile = current_user.profile
      if Feature.enabled?(:avatar) && profile.face_references.attached?
        Avatars::SelfieUpload.enqueue_saved!(profile) unless %w[pending ready].include?(profile.avatar_status)
        return advance_to(5)
      end

      file = params[:selfie]
      if file.present?
        result = Avatars::SelfieUpload.accept(file)
        unless result.ok
          flash.now[:alert] = result.error
          @step = 4
          render_step(4)
          return
        end
        Avatars::SelfieUpload.enqueue!(current_user.profile, file)
      end

      advance_to(5)
    end

    def handle_step_5
      current_user.update!(onboarding_completed_at: Time.current, onboarding_step: 5)
      redirect_to wardrobe_path, notice: "Welcome to your wardrobe!"
    end

    # Every id is loaded before any row is saved. An id left out of the payload is not a delete.
    def assign_existing_garments
      submitted = params[:existing_garments]
      return [] if submitted.blank? || !submitted.respond_to?(:keys)

      ids = submitted.keys
      garments = ids.map { |id| current_user.garments.find(id) }
      ids.zip(garments) do |id, garment|
        assign_existing_garment(garment, submitted[id])
      end
      garments
    end

    def assign_existing_garment(garment, entry)
      attrs = entry.permit(:name, :color, :size, :formality, :seasonality)
      garment.assign_attributes(
        name: attrs[:name],
        color_primary: attrs[:color],
        size: attrs[:size],
        formality: attrs[:formality],
        seasonality: attrs[:seasonality]
      )
    end

    def existing_garment_edits_invalid?(garments)
      garments.each(&:valid?)
      garments.any? { |garment| garment.errors.any? }
    end

    def saved_garments_for_review(edited)
      by_id = edited.index_by(&:id)
      current_user.garments.recent.map { |garment| by_id.fetch(garment.id, garment) }
    end

    def build_items(catalog, reviewed, custom_items)
      catalog_by_id = catalog.index_by { |i| i["id"] }
      result = []

      reviewed.each do |row|
        base = catalog_by_id[row["id"]] || {}
        result << base.merge(row.compact_blank)
      end

      custom_items.each do |item|
        next if item["name"].blank? || item["category"].blank?

        result << item
      end

      result
    end

    def advance_to(step)
      current_user.update!(onboarding_step: step)
      redirect_to onboarding_path
    end

    def render_step(step)
      @profile     ||= current_user.profile
      @measurement ||= current_user.body_measurement || BodyMeasurement.new
      @measurement_form ||= Profiles::MeasurementForm.new(
        measurement: current_user.body_measurement || BodyMeasurement.new
      )
      @catalog       = ::Options.fetch(:starter_catalog).map(&:stringify_keys).group_by { |i| i["category"] }
      @catalog_ids   = Array(session[:onboarding_catalog])
      @week_plan     = current_user.week_plans.order(created_at: :desc).first
      @week_plan     = refresh_first_week!(@week_plan) if step == 5
      render "onboarding/show"
    end

    # Step 6 redisplays whatever week was saved at wardrobe review. Once that Monday has passed, build
    # the current week the same way step 3 does. A Google calendar week for this Monday is left alone.
    def refresh_first_week!(week_plan)
      current_start = Planner::Week.current_start(current_user)
      return week_plan if week_plan&.week_start && week_plan.week_start >= current_start

      plan = Planner::WeekPlanner.ensure_week!(user: current_user)
      return plan if plan.source == "google"

      Planner::WeekPlanner.apply_demo_week!(plan)
      Planner::WeekPlanner.generate!(user: current_user, week_plan: plan)
      plan
    end

    def step0_params
      params.require(:user_profile).permit(:gender, :birthday)
    rescue ActionController::ParameterMissing
      {}
    end

    def step1_params
      params.require(:user_profile).permit(aesthetics: [], style_color_tones: [], brands: [])
    rescue ActionController::ParameterMissing
      {}
    end

    def measurement_params
      return {} if params[:body_measurement].blank?

      params.require(:body_measurement).permit(
        :measurement_system, *Profiles::MeasurementForm::INPUT_FIELDS.values.flatten
      )
    end

    # The unit radio alone is not a measurement. Choosing imperial and leaving every field blank stays optional.
    def measurement_entered?(submitted)
      Profiles::MeasurementForm::INPUT_FIELDS.values.flatten.any? { |field| submitted[field].present? }
    end
  end
end
