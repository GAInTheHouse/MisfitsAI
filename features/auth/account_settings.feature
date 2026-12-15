Feature: Account settings
  As a signed-in person
  I want to open account settings from Profile
  So that I can change my email or password

  Background:
    Given I am signed in as an onboarded user

  Scenario: Profile links to the account form
    When I visit "/profile"
    Then I should see "Account"
    When I click "Account"
    Then the current URL should include "/users/edit"
    And I should see "Account"
    And I should see "Update"
    And I should see "Current password"
