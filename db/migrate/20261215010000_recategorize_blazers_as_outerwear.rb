# frozen_string_literal: true

# Blazers were saved as tops (starter catalog, search kinds, and titles). The
# wardrobe badge, laundry interval, and shopping gap all read category.
class RecategorizeBlazersAsOuterwear < ActiveRecord::Migration[8.1]
  def up
    execute <<~'SQL'
      UPDATE garments
      SET category = 'outerwear'
      WHERE category = 'top'
        AND (
          sub_category = 'blazer'
          OR name ~* '\yblazer\y'
        )
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
