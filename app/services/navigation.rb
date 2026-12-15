# frozen_string_literal: true

module Navigation
  module_function

  def build(user)
    Progress.new(
      wardrobe_complete: wardrobe_complete?(user),
      calendar_complete: calendar_complete?(user),
      outfits_complete:  outfits_complete?(user),
      profile_complete:  profile_complete?(user)
    )
  end

  # Profile screens are controller steps 0 and 1. Leaving step 1 stores
  # onboarding_step >= 2, including an empty submit. A profile row, garments,
  # a week plan, or a Google connection do not mark it done.
  def profile_complete?(user)
    user.onboarding_complete? || user.onboarding_step >= 2
  end

  # The wardrobe check turns on after Build My Wardrobe advances past
  # controller step 3 (onboarding_step >= 4). A dress, or a visible top and
  # bottom, do not mark it done.
  def wardrobe_complete?(user)
    user.onboarding_complete? || user.onboarding_step >= 4
  end

  # Complete only when onboarding is finished. Google, a demo or google
  # source, and a non-none event do not mark the calendar step done.
  def calendar_complete?(user)
    user.onboarding_complete?
  end

  # Complete only when onboarding is finished. Outfit recommendations do not
  # mark the outfits step done.
  def outfits_complete?(user)
    user.onboarding_complete?
  end
end
