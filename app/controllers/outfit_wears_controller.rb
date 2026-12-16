# frozen_string_literal: true

class OutfitWearsController < ApplicationController
  before_action :authenticate_user!

  def update
    @outfit = OutfitRecommendation.joins(:week_plan).where(week_plans: { user_id: current_user.id }).find(params[:id])
    notice = wear_notice(@outfit.toggle_worn!)
    forecast = Planner::Weather.current_for(current_user)
    respond_to do |format|
      format.turbo_stream do
        flash.now[:notice] = notice
        # update, not replace: shared/flash has no #flash wrapper, so replace would remove the container.
        render turbo_stream: [
          turbo_stream.replace(
            helpers.dom_id(@outfit, :timeline),
            partial: "today_outfits/segment",
            locals: { outfit: @outfit, forecast:, marker: timeline_marker?(@outfit) }
          ),
          turbo_stream.update("flash", partial: "shared/flash")
        ]
      end
      format.html { redirect_to today_outfits_path(date: @outfit.date.iso8601), notice: notice }
    end
  end

  private

  def timeline_marker?(outfit)
    outfit.week_plan.outfit_recommendations.where(date: outfit.date).many?
  end

  def wear_notice(flips)
    @outfit.worn? ? confirm_wear_notice(flips) : undo_wear_notice(flips)
  end

  def confirm_wear_notice(flips)
    return "Marked as worn. Nothing is due for laundry yet." if flips.empty?

    ready = flips.map { |garment| "#{garment.name} is ready to wash after #{garment.wash_limit_phrase}." }
    hint = "Undo if you didn't wear this, or mark #{flips.one? ? "it" : "them"} washed in Laundry & wear history."
    (ready + still_clean_sentences + [ hint ]).join(" ")
  end

  def still_clean_sentences
    @outfit.garments_in_display_order.select(&:clean?).map do |garment|
      "#{garment.name} is still clean (#{garment.wears_since_wash} of #{garment.effective_wash_threshold})."
    end
  end

  def undo_wear_notice(flips)
    return "Undid that wear." if flips.empty?

    restored = flips.map do |garment|
      "#{garment.name} is clean again (#{garment.wears_since_wash} of #{garment.effective_wash_threshold})."
    end
    "Undid that wear. #{restored.join(" ")}"
  end
end
