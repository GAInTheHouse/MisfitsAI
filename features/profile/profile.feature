Feature: Profile
  As a signed-in user
  I want to manage my style profile
  So that outfit recommendations match my preferences

  Background:
    Given I am signed in as an onboarded user

  @javascript
  Scenario: Save personal section
    Given I visit "/profile"
    When I choose gender "Female" in the personal section
    And I click "Save" in the personal section
    Then I should see "Saved"

  @javascript
  Scenario: Save measurements
    Given I visit "/profile"
    When I fill in "Height (cm)" with "170"
    And I fill in "Weight (kg)" with "65"
    And I click "Save" in the measurements section
    Then I should see "Saved"

  @javascript
  Scenario: A color cannot be both favorite and avoided
    Given I visit "/profile"
    When I select "Navy" as both a favorite and an avoided color
    And I click "Save" in the style section
    Then I should see "A color can't be both favorite and avoided"

  @javascript
  Scenario: Save sizes
    Given I visit "/profile"
    When I select "M" as my top size
    And I select "M" as my bottom size
    And I click "Save" in the sizes section
    Then I should see "Saved"

  @javascript
  Scenario: Save a shoe size with its sizing system
    Given I visit "/profile"
    When I enter "10" as my shoe size in the "US" system
    And I click "Save" in the sizes section
    Then I should see "Saved: 10 (US)"
    And my shoe size should be saved as "10" in the "US" system

  @javascript
  Scenario: A shoe size needs a sizing system
    Given I visit "/profile"
    When I enter "42" as my shoe size without a sizing system
    And I click "Save" in the sizes section
    Then I should see "Choose the sizing system for your shoe size"
    And my shoe size should not be saved

  @javascript
  Scenario: Saving the same section twice keeps updating it
    Given I visit "/profile"
    When I enter "10" as my shoe size in the "US" system
    And I click "Save" in the sizes section
    Then I should see "Saved: 10 (US)"
    When I enter "42" as my shoe size without a sizing system
    And I click "Save" in the sizes section
    Then I should see "Choose the sizing system for your shoe size"
    And my shoe size should be saved as "10" in the "US" system

  @javascript
  Scenario: Discard reverts changes
    Given I visit "/profile"
    When I change the "Gender" field to "Male"
    Then I should see the Save bar
    When I click "Discard"
    Then the "Gender" field should be reverted

  @javascript
  Scenario: Swatches highlight immediately on click before saving
    Given I visit "/profile"
    When I click the "Medium" skin tone swatch
    Then the "Medium" skin tone swatch should be highlighted before saving
    When I click the "Dark" skin tone swatch
    Then the "Dark" skin tone swatch should be highlighted before saving
    And the "Medium" skin tone swatch should not be highlighted
    When I click the "Blue" favorite color swatch
    And I click the "Green" favorite color swatch
    Then the "Blue" favorite color swatch should be highlighted before saving
    And the "Green" favorite color swatch should be highlighted before saving
    When I click the "Blue" favorite color swatch
    Then the "Blue" favorite color swatch should not be highlighted
    When I click the "Red" avoided color swatch
    Then the "Red" avoided color swatch should be highlighted before saving
