require "test_helper"

class ApplicationHelperTest < ActionView::TestCase
  test "quantities drop insignificant zeros" do
    assert_equal "24 kg", grams(24_000)
    assert_equal "1.25 kg", grams(1250)
    assert_equal "9.5 ml", grams(9.5, "ml")
    assert_equal "340 g", grams(340)
    assert_equal "138", Fmt.qty(138.0)
    assert_equal "12.5", Fmt.qty(12.5)
  end

  test "channel labels" do
    assert_equal "B2B", channel_label("b2b")
    assert_equal "Gift box", channel_label("gift_box")
  end
end
