@javascript
Feature: Phone nav keeps Shop and wardrobe labels stay on one line
  As a signed-in user on a phone
  I want the same destinations as the desktop header, with labels that stay intact
  So that Shop is reachable and wardrobe status is easy to scan

  Scenario: Shop stays in the phone bar and the header takes over at the desktop breakpoint
    Given I am signed in as an onboarded user
    When I view the wardrobe at 360 by 800
    Then the phone bar shows these tabs in order:
      | Wardrobe |
      | Shop     |
      | Calendar |
      | Outfits  |
      | Profile  |
    And the header navigation is not visible
    And the phone "Shop" tab points to "/shop"
    When I open the phone "Shop" tab
    Then I should see "Shop to Complete Your Wardrobe"
    And the phone "Shop" tab is active
    When I view the page at 768 by 800
    Then the header navigation shows these links in order:
      | Wardrobe |
      | Shop     |
      | Calendar |
      | Outfits  |
      | Profile  |
    And the phone bar is not visible
    When I view the page at 320 by 800
    Then the phone bar tabs fit inside the bar

  Scenario: Wardrobe status, the week link, and the add tabs stay on their rows at 360px
    Given the "photo_intake" feature is enabled
    And the "receipts" feature is enabled
    And I am signed in as an onboarded user
    And my wardrobe contains:
      | name               | category | formality    | laundry_status |
      | White Oxford Shirt | top      | business     | in_laundry     |
      | Khaki Chinos       | bottom   | smart_casual | clean          |
    When I view the wardrobe at 360 by 800
    Then the laundry status is one line
    And the wear-history link is one line and contains "→"
    And the wear-history link sits below the laundry status
    And "Next: plan your week" is one line below the "Wardrobe" heading
    And the add tabs "Photo AI", "Describe item", and "Receipt" share one row
    And the add tabs "Manual" and "Search" share a lower row
    And the "Describe item" tab is selected
    When I view the page at 640 by 800
    Then the laundry status and the wear-history link share one row
    And "Next: plan your week" sits on the "Wardrobe" heading's row
