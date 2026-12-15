# frozen_string_literal: true

When("I view the wardrobe at {int} by {int}") do |width, height|
  resize_viewport(width, height)
  visit wardrobe_path
end

When("I view the page at {int} by {int}") do |width, height|
  resize_viewport(width, height)
end

Then("the phone bar shows these tabs in order:") do |table|
  expect(phone_tab_labels).to eq(table.raw.flatten)
end

Then("the header navigation is not visible") do
  expect(page).to have_css("header nav", visible: :hidden)
end

Then("the header navigation shows these links in order:") do |table|
  labels = page.all("header nav a", visible: :visible).map(&:text)
  expect(labels).to eq(table.raw.flatten)
end

Then("the phone {string} tab points to {string}") do |label, path|
  expect(page).to have_link(label, href: path, visible: :visible)
  expect(find(phone_tab_css, exact_text: label)[:href]).to end_with(path)
end

When("I open the phone {string} tab") do |label|
  find(phone_tab_css, exact_text: label).click
end

Then("the phone {string} tab is active") do |label|
  active = find(phone_tab_css, exact_text: label)
  expect(active[:class]).to include("font-semibold")
  page.all(:css, phone_tab_css).each do |tab|
    next if tab.text == label

    expect(tab[:class]).not_to include("font-semibold")
  end
end

Then("the phone bar is not visible") do
  expect(page).to have_css(phone_bar_css, visible: :hidden)
end

Then("the phone bar tabs fit inside the bar") do
  bar = find(phone_bar_css, visible: :visible)
  bar_box = box_for(bar)
  page.all(:css, phone_tab_css, visible: :visible).each do |tab|
    tab_box = box_for(tab)
    expect(tab_box["left"]).to be >= bar_box["left"] - 1
    expect(tab_box["right"]).to be <= bar_box["right"] + 1
  end
end

Then("the laundry status is one line") do
  expect(one_line?(laundry_status_node)).to be true
end

Then("the wear-history link is one line and contains {string}") do |marker|
  link = wear_history_link
  expect(link.text).to include(marker)
  expect(one_line?(link)).to be true
end

Then("the wear-history link sits below the laundry status") do
  expect(box_for(wear_history_link)["top"]).to be >= box_for(laundry_status_node)["bottom"] - 1
end

Then("the laundry status and the wear-history link share one row") do
  status = box_for(laundry_status_node)
  link = box_for(wear_history_link)
  expect(link["top"]).to be_within(2).of(status["top"])
  expect(link["left"]).to be > status["right"]
end

Then("{string} is one line below the {string} heading") do |label, heading|
  link = find_link(label)
  title = find("h1", exact_text: heading)
  expect(one_line?(link)).to be true
  expect(box_for(link)["top"]).to be > box_for(title)["bottom"]
end

Then("{string} sits on the {string} heading's row") do |label, heading|
  link = box_for(find_link(label))
  title = box_for(find("h1", exact_text: heading))
  expect(link["left"]).to be > title["right"]
  expect(link["top"]).to be < title["bottom"]
  expect(link["bottom"]).to be > title["top"]
end

Then("the add tabs {string}, {string}, and {string} share one row") do |first, second, third|
  tops = [ first, second, third ].map { |label| tab_top(label) }
  expect(tops.uniq).to eq([ tops.first ])
end

Then("the add tabs {string} and {string} share a lower row") do |first, second|
  first_top = tab_top(first)
  second_top = tab_top(second)
  expect(first_top).to eq(second_top)
  expect(first_top).to be > tab_top("Photo AI")
end

Then("the {string} tab is selected") do |label|
  expect(page).to have_css("[role=tab][aria-selected=true]", exact_text: label)
end

# Cuprite's window size can include chrome, so grow the window until the layout viewport matches.
def resize_viewport(width, height)
  page.current_window.resize_to(width, height)
  inner = page.evaluate_script("window.innerWidth").to_i
  page.current_window.resize_to(width + (width - inner), height) if inner != width
end

def phone_bar_css
  "nav.md\\:hidden"
end

def phone_tab_css
  "#{phone_bar_css} a"
end

def phone_tab_labels
  page.all(:css, phone_tab_css, visible: :visible).map(&:text)
end

def laundry_status_node
  find("span", text: /in laundry ·/)
end

def wear_history_link
  find_link("Laundry & Wear History →")
end

# Padding and nested <strong> tags add boxes, so "one line" means every text fragment shares a top.
def one_line?(node)
  node.evaluate_script(<<~JS)
    (function() {
      const range = document.createRange();
      range.selectNodeContents(this);
      const tops = Array.from(range.getClientRects()).map((rect) => Math.round(rect.top));
      return tops.length > 0 && new Set(tops).size === 1;
    }).call(this)
  JS
end

def box_for(node)
  raw = node.evaluate_script(<<~JS)
    (function() {
      const rect = this.getBoundingClientRect();
      return { top: rect.top, right: rect.right, bottom: rect.bottom, left: rect.left };
    }).call(this)
  JS
  raw.transform_keys(&:to_s)
end

def tab_top(label)
  find("[role=tab]", exact_text: label).evaluate_script("this.offsetTop")
end
