require "application_system_test_case"

class BackLinkNavigationTest < ApplicationSystemTestCase
  test "card back link returns to board filter view when navigating from it" do
    sign_in_as(users(:david))

    filter_url = board_url(boards(:writebook), creator_ids: [ users(:david).id ])
    visit filter_url
    click_on cards(:logo).title

    back_link = find("a.btn--back")
    assert_selector "a.btn--back strong", text: "Back to Writebook"
    back_link.click
    assert_current_path filter_url, ignore_query: false
  end

  test "card back link returns to global filter view when navigating from it" do
    sign_in_as(users(:kevin))

    filter_url = cards_url(creator_ids: [ users(:kevin).id ])
    visit filter_url
    click_on cards(:text).title

    assert_selector "a.btn--back strong", text: "Back to all boards"
    find("a.btn--back").click
    assert_current_path filter_url, ignore_query: false
  end

  test "card back link returns to activity page when navigating from it" do
    sign_in_as(users(:david))

    assert_text "Layout is broken"
    click_on "Layout is broken"

    assert_selector "a.btn--back strong", text: "Back to Home"
    find("a.btn--back").click
    assert_current_path root_path
  end

  test "card back link returns to activity page when navigating from it without trailing slash" do
    sign_in_as(users(:david))

    activity_url_without_trailing_slash = root_url.chomp("/")
    visit activity_url_without_trailing_slash
    assert_text "Layout is broken"
    click_on "Layout is broken"

    assert_selector "a.btn--back strong", text: "Back to Home"
    find("a.btn--back").click
    assert_current_path activity_url_without_trailing_slash
  end

  test "card back link is not rewritten when navigating from a non-filter page" do
    sign_in_as(users(:david))

    visit account_settings_url
    click_on "Invite people"
    visit card_url(cards(:logo))

    assert_selector "a.btn--back strong", text: "Back to Writebook"
  end

  test "card back link still returns to global filter view after moving card to another column" do
    sign_in_as(users(:kevin))

    card = cards(:text)
    other_column = card.board.columns.where.not(id: card.column_id).first
    filter_url = cards_url(creator_ids: [ users(:kevin).id ])

    visit filter_url
    click_on card.title
    assert_selector "a.btn--back strong", text: "Back to all boards"

    within(".card__stages") { click_button other_column.name }
    assert_selector ".card__column-name--current", text: /\A#{Regexp.escape(other_column.name)}\z/i

    assert_selector "a.btn--back strong", text: "Back to all boards"
    find("a.btn--back").click
    assert_current_path filter_url, ignore_query: false
  end

  test "card back link still returns to global filter view after closing a card and refreshing" do
    sign_in_as(users(:kevin))

    card = cards(:text)
    filter_url = cards_url(creator_ids: [ users(:kevin).id ])

    visit filter_url
    click_on card.title
    assert_selector "a.btn--back strong", text: "Back to all boards"

    within(".card__stages") { click_button "Done" }
    assert_selector ".card-perma__closure-message", text: "Completed by"

    execute_script(<<~JS)
      window.addEventListener("turbo:morph", () => { document.documentElement.dataset.testMorphed = "true" }, { once: true })
      Turbo.renderStreamMessage('<turbo-stream action="refresh"></turbo-stream>')
    JS
    assert_selector "html[data-test-morphed='true']"

    assert_selector "a.btn--back strong", text: "Back to all boards"
    find("a.btn--back").click
    assert_current_path filter_url, ignore_query: false
  end
end
