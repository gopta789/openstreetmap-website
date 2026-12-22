# frozen_string_literal: true

require "application_system_test_case"

class IndexTest < ApplicationSystemTestCase
  test "allows exporting an area exactly at the API limit" do
    visit "/export#map=9/51.25/0.25"

    within ".export_form" do
      click_on "Manually select a different area"
      assert_selector "#export_osm_too_large"

      fill_in "minlon", :with => "0"
      fill_in "maxlon", :with => "0.5"
      fill_in "minlat", :with => "51"
      fill_in("maxlat", :with => "51.5").send_keys :tab

      assert_button "Export"
      assert_no_selector "#export_osm_too_large"
    end
  end

  test "does not repeat the world when fully zoomed out" do
    visit root_path(:anchor => "map=0/0/0")

    within "#map" do
      assert_selector ".control-button.disabled .bi-dash-lg"
      click_on "Share"
      # the sidebar makes the map narrower, so it can be zoomed out a bit more
      click_on "Zoom Out"
      assert_selector ".control-button.disabled .bi-dash-lg"
    end

    # the map shows every longitude exactly once
    embed_link = find_by_id("embed_link", :visible => :all)
    west, _, east, = Rack::Utils.parse_query(URI(embed_link[:href]).query)["bbox"].split(",").map(&:to_f)
    assert_in_delta 360, east - west, 1

    # the URL keeps a whole number zoom level
    assert_match %r{#map=\d+/}, current_url
  end

  # Different widths have minimum zooms that round down and up to a whole number
  [1400, 1536].each do |width|
    test "zooms between the minimum and the next zoom level in a #{width}px wide window" do
      window = page.driver.browser.manage.window
      original_size = window.size
      window.resize_to(width, 900)

      visit root_path(:anchor => "map=3/20/0")
      assert_no_selector "#map .control-button.disabled .bi-dash-lg"

      origin = Selenium::WebDriver::WheelActions::ScrollOrigin.element(find_by_id("map").native, 200, -100)
      page.driver.browser.action.scroll_from(origin, 0, 120).perform
      assert_selector "#map .control-button.disabled .bi-dash-lg"
      assert_current_path %r{#map=2/}, :url => true

      # scrolling further doesn't move the map
      url = current_url
      page.driver.browser.action.scroll_from(origin, 0, 120).perform
      sleep 0.5
      assert_equal url, current_url

      within("#map") { click_on "Zoom In" }
      assert_current_path %r{#map=3/}, :url => true
    ensure
      window.resize_to(original_size.width, original_size.height)
    end
  end

  test "keeps typed export coordinates when the map finishes moving" do
    visit "/export#map=9/51.25/0.25"

    within ".export_form" do
      click_on "Manually select a different area"
      fill_in "minlon", :with => "0"
      # Moving to the next field commits the previous one, which pans the map
      fill_in "maxlon", :with => "0.5"
    end

    # Leaflet sets this class on the map while a pan is animating
    assert_selector "#map .leaflet-pan-anim"
    assert_no_selector "#map .leaflet-pan-anim"

    assert_field "maxlon", :with => "0.5"
  end

  test "shows the selected area in the export coordinates" do
    visit "/export#map=9/51.25/0.25"

    within ".export_form" do
      assert_field "minlon", :with => /\d/
      original_value = find_field("minlon").value

      click_on "Manually select a different area"

      assert_no_field "minlon", :with => original_value
      assert_operator find_field("minlon").value.to_f, :>, original_value.to_f
    end
  end

  test "should remove and add an overlay on share button click" do
    node = create(:node)

    visit node_path(node)

    assert_selector "#content.overlay-right-sidebar"

    within "#map" do
      click_on "Share"
    end

    assert_no_selector "#content.overlay-right-sidebar"

    within "#map" do
      click_on "Share"
    end

    assert_selector "#content.overlay-right-sidebar"
  end

  test "should add an overlay on close" do
    node = create(:node)

    visit node_path(node)

    within "#map" do
      click_on "Share"
    end

    assert_no_selector "#content.overlay-right-sidebar"

    within "#map-ui" do
      click_on "Close"
    end

    assert_selector "#content.overlay-right-sidebar"
  end

  test "should not add overlay when not closing right menu popup" do
    node = create(:node)

    visit node_path(node)

    within "#map" do
      click_on "Share"
      click_on "Legend"
    end

    assert_no_selector "#content.overlay-right-sidebar"

    within "#map" do
      click_on "Layers"
    end

    assert_no_selector "#content.overlay-right-sidebar"

    within "#map" do
      click_on "Legend"
    end

    assert_no_selector "#content.overlay-right-sidebar"

    within "#map" do
      click_on "Legend"
    end

    assert_selector "#content.overlay-right-sidebar"
  end

  test "node included in edit link" do
    node = create(:node)
    visit node_path(node)
    assert_selector "#editanchor[href*='?node=#{node.id}#']"

    find("#sidebar .btn-close").click
    assert_no_selector "#editanchor[href*='?node=#{node.id}#']"
  end

  test "note included in edit link" do
    note = create(:note_with_comments)
    visit note_path(note)
    assert_selector "#editanchor[href*='?note=#{note.id}#']"

    find("#sidebar .btn-close").click
    assert_no_selector "#editanchor[href*='?note=#{note.id}#']"
  end

  test "can navigate from hidden note to visible note" do
    sign_in_as(create(:moderator_user))
    hidden_note = create(:note, :status => "hidden", :description => "Hidden Note Description")
    create(:note_comment, :note => hidden_note, :body => "this-is-a-hidden-note", :event => "opened")
    position = (1.003 * GeoRecord::SCALE).to_i
    visible_note = create(:note, :latitude => position, :longitude => position, :description => "Visible Note Description")
    create(:note_comment, :note => visible_note, :body => "this-is-a-visible-note", :event => "opened")

    visit root_path(:anchor => "map=15/1/1") # view place of hidden note in case it is not rendered during note_path(hidden_note)
    visit note_path(hidden_note)

    within "#map" do
      click_on "Layers"
    end
    within "#map-ui" do
      check "Map Notes"
    end

    within_sidebar do
      assert_text "Hidden Note Description"
    end

    visible_note_marker = find(".leaflet-marker-icon[title=this-is-a-visible-note]")
    visible_note_marker.click

    within_sidebar do
      assert_text "Visible Note Description"
    end
  end
end
