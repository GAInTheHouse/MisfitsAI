# frozen_string_literal: true

class CreatePurchaseRecommendations < ActiveRecord::Migration[8.1]
  def change
    create_table :purchase_recommendations, id: :uuid do |t|
      t.references :user, null: false, foreign_key: true, type: :uuid
      t.string :gap_key, null: false
      t.string :title, null: false
      t.string :category, null: false
      t.string :sub_category
      t.string :color_primary
      t.string :formality
      t.string :seasonality
      t.text :rationale
      t.integer :impact_score, null: false, default: 0
      t.string :status, null: false, default: "active"
      t.jsonb :options, null: false, default: []
      t.jsonb :context_signals, null: false, default: {}
      t.references :purchased_garment, foreign_key: { to_table: :garments }, type: :uuid
      t.datetime :purchased_at
      t.datetime :dismissed_at

      t.timestamps
    end

    add_index :purchase_recommendations, [ :user_id, :status ]
    add_index :purchase_recommendations, [ :user_id, :gap_key ]

    create_table :purchase_recommendation_events, id: :uuid do |t|
      t.references :user, null: false, foreign_key: true, type: :uuid
      t.references :purchase_recommendation, null: false, foreign_key: true, type: :uuid
      t.string :event_type, null: false
      t.integer :option_index
      t.jsonb :metadata, null: false, default: {}

      t.timestamps
    end

    add_index :purchase_recommendation_events, [ :purchase_recommendation_id, :event_type ],
              name: "idx_pr_events_on_rec_and_type"
    add_index :purchase_recommendation_events, [ :user_id, :event_type, :created_at ],
              name: "idx_pr_events_on_user_type_created"
  end
end
