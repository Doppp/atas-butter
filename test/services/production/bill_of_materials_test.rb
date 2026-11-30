require "test_helper"

# Replays the original Butter Calculator ("50g" tab) cell by cell.
class Production::BillOfMaterialsTest < ActiveSupport::TestCase
  def bom(code, qty) = Production::BillOfMaterials.for(Sku.find_by!(code:), qty)
  def amt(line, key) = line.ingredients.find { |ing, _| ing.key == key }&.last&.round(2)

  test "salted: 18 packs need 900 g butter, 4.5 g fine salt, 9 g flakes" do
    l = bom("SA-50", 18)
    assert_equal 900, l.butter_g.round(2)
    assert_equal BigDecimal("4.5"), amt(l, "fine_sea_salt")
    assert_equal 9, amt(l, "sea_salt_flakes")
  end

  test "gula melaka: 28 packs need 1000 g butter and 8 blocks" do
    l = bom("GU-50", 28)
    assert_equal 1000, l.butter_g.round(2)
    assert_equal 5, amt(l, "fine_sea_salt")
    assert_equal 10, amt(l, "sea_salt_flakes")
    assert_equal 8, amt(l, "gula_melaka")
  end

  test "yuzu: 20 packs need 909.09 g butter and 90.91 g paste" do
    l = bom("YZ-50", 20)
    assert_equal BigDecimal("909.09"), l.butter_g.round(2)
    assert_equal BigDecimal("4.55"), amt(l, "fine_sea_salt")
    assert_equal BigDecimal("90.91"), amt(l, "yuzu_paste")
    assert_nil amt(l, "sea_salt_flakes")
  end

  test "kombu: 143 packs need 5296.30 g butter and 1853.70 g paste" do
    l = bom("KB-50", 143)
    assert_equal BigDecimal("5296.30"), l.butter_g.round(2)
    assert_equal BigDecimal("1853.70"), amt(l, "kombu_paste")
  end

  test "mala: 34 packs need 1700 g butter, 170 ml powder, 34 ml paste" do
    l = bom("ML-50", 34)
    assert_equal 1700, l.butter_g.round(2)
    assert_equal 170, amt(l, "mala_powder")
    assert_equal 34, amt(l, "mala_paste")
  end

  test "unsalted and smoked follow the plain recipes" do
    assert_equal 0, bom("US-50", 0).butter_g
    assert_empty bom("US-50", 4).ingredients
    assert_equal 200, bom("SM-50", 4).butter_g
  end

  test "25 g slabs use half the butter of 50 g ones" do
    assert_equal BigDecimal("1136.36"), bom("YZ-50", 25).butter_g.round(2)   # the "15 Jan" tab
    assert_equal BigDecimal("568.18"), bom("YZ-25", 25).butter_g.round(2)
  end

  test "rejects non-slab SKUs" do
    assert_raises(ArgumentError) { bom("TP", 1) }
  end
end
