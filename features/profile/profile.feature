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
  Scenario: Save measurements in US/imperial units
    Given I visit "/profile"
    When I choose "US / Imperial (ft, in, lb)" units for my measurements
    And I fill in "Height (ft)" with "5"
    And I fill in "Height (in)" with "10"
    And I fill in "Weight (lb)" with "165"
    And I click "Save" in the measurements section
    Then I should see "Saved"
    And my measurements should be stored as 177.8 cm and 74.84 kg
    When I visit "/profile"
    Then the "Weight (lb)" measurement should show "165"

  @javascript
  Scenario: Switching units converts what I typed
    Given I visit "/profile"
    When I fill in "Height (cm)" with "180"
    And I fill in "Weight (kg)" with "80"
    And I choose "US / Imperial (ft, in, lb)" units for my measurements
    Then the "Height (ft)" measurement should show "5"
    And the "Height (in)" measurement should show "10.9"
    And the "Weight (lb)" measurement should show "176.4"
    When I click "Discard" in the measurements section
    Then the "Height (cm)" measurement should show ""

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

  Scenario: Several photos of my face are all saved
    Given I visit "/profile"
    When I upload "outfit.jpg" and "garment.jpg" as photos of my face
    Then I should see "Added 2 photos of your face"
    And I should have 2 saved face photos

  Scenario: Save and remove a photo of my face
    Given I visit "/profile"
    When I upload "outfit.jpg" as a photo of my face
    Then I should see "Added 1 photo of your face"
    And I should have 1 saved face photo
    When I remove a saved face photo
    Then I should see "Removed that photo."
    And I should have 0 saved face photos

  Scenario: Removing the second face photo leaves the first
    Given I visit "/profile"
    When I upload "outfit.jpg" and "garment.jpg" as photos of my face
    Then I should see "Added 2 photos of your face"
    And I should have 2 saved face photos
    When I remove face photo 2 of 2
    Then I should see "Removed that photo."
    And I should have 1 saved face photo
    And only the earlier face photo should remain

  Scenario: A file that is not an image is not kept as a face photo
    Given I visit "/profile"
    When I upload "document.pdf" as a photo of my face
    Then I should see "Please upload a JPEG, PNG, WebP or HEIC image"
    And I should have 0 saved face photos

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

  @javascript
  Scenario: Color swatches show their names
    Given I visit "/profile"
    Then each profile color row shows these names under the dots:
      | Black  |
      | White  |
      | Grey   |
      | Navy   |
      | Blue   |
      | Green  |
      | Olive  |
      | Brown  |
      | Beige  |
      | Red    |
      | Pink   |
      | Yellow |
    And the unchecked white swatches should have a darker border
    When I click the "White" favorite color swatch
    Then the "White" favorite color swatch should be highlighted before saving
    And the "White" favorite color should submit "white"
