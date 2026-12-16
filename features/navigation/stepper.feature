Feature: Navigation stepper
  As a user setting up my wardrobe
  I want to see my progress
  So that I know what steps remain

  Background:
    Given the "onboarding" feature is enabled
    And I am signed in as a new user

  @javascript
  Scenario: Desktop onboarding does not show the setup stepper
    When I visit "/onboarding"
    Then the setup stepper should not be visible

  Scenario: A new user at step 0 with a top and a bottom has no checks
    Given my wardrobe contains:
      | name               | category | formality | color |
      | White Oxford Shirt | top      | business  | white |
      | Black Dress Pants  | bottom   | business  | black |
    When I visit "/onboarding"
    Then the "Wardrobe" stepper step should be incomplete
    And the "Calendar" stepper step should be incomplete
    And the "Outfits" stepper step should be incomplete
    And the "Profile" stepper step should be incomplete

  Scenario: Profile is complete at step 2 and the later steps stay open
    Given I am on step 2 of onboarding
    Then the "Profile" stepper step should be complete
    And the "Wardrobe" stepper step should be incomplete
    And the "Calendar" stepper step should be incomplete
    And the "Outfits" stepper step should be incomplete

  Scenario: The photo step checks wardrobe and profile after a demo week exists
    Given I am on step 4 of onboarding
    And I have outfit recommendations for this week
    When I visit "/onboarding"
    Then the "Wardrobe" stepper step should be complete
    And the "Profile" stepper step should be complete
    And the "Calendar" stepper step should be incomplete
    And the "Outfits" stepper step should be incomplete
    And I should see "Step 5 of 6"

  Scenario: The first-week step checks wardrobe and profile after a demo week exists
    Given I am on step 5 of onboarding
    And I have outfit recommendations for this week
    When I visit "/onboarding"
    Then the "Wardrobe" stepper step should be complete
    And the "Profile" stepper step should be complete
    And the "Calendar" stepper step should be incomplete
    And the "Outfits" stepper step should be incomplete
    And I should see "Step 6 of 6"

  Scenario: Stepper is hidden after onboarding is complete
    Given I am signed in as an onboarded user
    When I visit "/wardrobe"
    Then the setup stepper should not be visible

  @mobile @javascript
  Scenario: Stepper stays hidden on a phone after onboarding is complete
    Given I am signed in as an onboarded user
    When I visit "/wardrobe"
    Then the setup stepper should not be visible

  @mobile @javascript
  Scenario: Mobile tab bar is visible on narrow screens
    When I visit "/wardrobe"
    Then I should see the mobile tab bar
