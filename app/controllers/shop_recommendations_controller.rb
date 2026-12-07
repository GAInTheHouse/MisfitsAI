# frozen_string_literal: true

class ShopRecommendationsController < ApplicationController
  before_action :set_recommendation, only: %i[click purchase dismiss]

  def index
    @recommendations = current_user.purchase_recommendations.active.to_a
    if @recommendations.empty?
      @recommendations = Shopping::RecommendationBuilder.call(user: current_user)
    end
    @purchased = current_user.purchase_recommendations.purchased.includes(:purchased_garment).limit(6)

    @recommendations.each do |rec|
      Shopping::TrackEvent.call(user: current_user, recommendation: rec, event_type: "view")
    end
  end

  def refresh
    if current_user
      dismissed_recs = current_user.purchase_recommendations.where(status: "dismissed")
      dismissed_ids = dismissed_recs.pluck(:id)
      PurchaseRecommendationEvent.where(purchase_recommendation_id: dismissed_ids).delete_all if dismissed_ids.any? && defined?(PurchaseRecommendationEvent)
      dismissed_recs.delete_all
    end
    Shopping::RecommendationBuilder.call(user: current_user)
    redirect_to shop_recommendations_path, notice: "Updated your wardrobe gap recommendations."
  end

  def click
    option = @recommendation.option_at(params[:option_index])
    if option && option["url"].present?
      Shopping::TrackEvent.call(
        user: current_user,
        recommendation: @recommendation,
        event_type: "click",
        option_index: params[:option_index].to_i,
        metadata: { brand: option["brand"], url: option["url"] }
      )
      redirect_to option["url"], allow_other_host: true
    else
      redirect_to shop_recommendations_path, alert: "That product link is no longer available."
    end
  end

  def purchase
    garment = Shopping::MarkPurchased.call(
      user: current_user,
      recommendation: @recommendation,
      option_index: params[:option_index]
    )
    redirect_to shop_recommendations_path,
                notice: "Added #{garment.name} to your wardrobe! Future outfits will include this piece."
  end

  def dismiss
    @recommendation.update!(status: "dismissed", dismissed_at: Time.current)
    Shopping::TrackEvent.call(user: current_user, recommendation: @recommendation, event_type: "dismiss")
    redirect_to shop_recommendations_path, notice: "Dismissed #{@recommendation.title}."
  end

  private

  def set_recommendation
    @recommendation = current_user.purchase_recommendations.find(params[:id])
  end
end
