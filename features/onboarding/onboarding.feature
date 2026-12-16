Feature: Onboarding
  As a new user
  I want a guided setup
  So that I get useful outfits on day one

  Background:
    Given the "onboarding" feature is enabled

  @javascript
  Scenario: Complete onboarding with the starter catalog
    Given I have just signed up with email "new@example.com"
    Then I should be on the onboarding page
    When I choose gender "Female" and continue
    And I choose aesthetics "Casual" and "Minimalist" and continue
    And I select "White T-shirt", "Blue Jeans" and "White Sneakers" from the catalog
    And I continue through step 2
    And I click "Build My Wardrobe"
    And I click "Skip for now"
    Then I should see "Your first week of outfits"
    When background jobs finish
    When I click "Enter My Wardrobe"
    Then I should be on the wardrobe page

  Scenario: Invalid birthday blocks Continue
    Given I have just signed up with email "bday@example.com"
    When I fill in "Birthday" with "not-a-date"
    And I click "Continue"
    Then I should see "Use YYYY-MM-DD format"

  Scenario: Continue with no dress-for choice stays on the step
    Given I have just signed up with email "gender@example.com"
    When I click "Continue"
    Then I should see "Choose Women's, Men's, or Non-binary"
    And I should see "Tell us about you"
    And I should not see "Your style"

  Scenario: Building an empty wardrobe shows a validation message
    Given I have just signed up with email "empty@example.com"
    When I continue through step 0
    And I continue through step 1
    And I continue through step 2
    And I click "Build My Wardrobe"
    Then I should see "Add at least one item to continue."
    And I should see "Review your wardrobe"

  @javascript
  Scenario: A custom item can be added in step 3
    Given I have just signed up with email "custom@example.com"
    When I continue through step 0
    And I continue through step 1
    And I select "White T-shirt" and "Blue Jeans" from the catalog
    And I continue through step 2
    And I click "Add custom item"
    And I fill in the custom item name "Linen Shirt" with category "Top"
    Then I should see "Linen Shirt"

  Scenario: Refreshing resumes at the same step
    Given I have just signed up with email "refresh@example.com"
    When I continue through step 0
    And I visit "/onboarding"
    Then I should see "Your style"

  Scenario: Enter My Wardrobe completes onboarding
    Given I am on step 5 of onboarding
    When I click "Enter My Wardrobe"
    Then I should be on the wardrobe page
    And I should be onboarded

  @javascript
  Scenario: Photos of you stays on the closet step
    Given I am on step 2 of onboarding
    When I expand "Add your own items"
    And I open the "Photo" tab
    And I click "Photos of you"
    Then I should see "Photos of your face"
    And I should not see "Content missing"
    And I should be on the onboarding page

  @javascript
  Scenario: The closet panel says Collapse while it is open
    Given I am on step 2 of onboarding
    Then I should see "Expand"
    And I should not see "Collapse"
    When I expand "Add your own items"
    Then I should see "Collapse"
    And I should not see "Expand"
    When I expand "Add your own items"
    Then I should see "Expand"
    And I should not see "Collapse"
