require "test_helper"

class ImportsControllerTest < ActionDispatch::IntegrationTest
  setup { travel_to Time.zone.parse("2026-12-01 10:00") }

  test "uploads a Shopify CSV" do
    post imports_path, params: { format_type: "shopify_csv", file: fixture_file_upload("shopify_orders.csv", "text/csv") }
    batch = ImportBatch.last
    assert_redirected_to import_path(batch)
    follow_redirect!
    assert_select "td", /unknown item/
  end

  test "imports sample data and downloads samples" do
    post sample_imports_path(kind: "shopify_csv")
    assert ImportBatch.last.created_count.positive?
    get download_sample_imports_path("google_form_csv")
    assert_equal "text/csv", response.media_type
    assert_match(/Butter 12/, response.body)
  end
end
