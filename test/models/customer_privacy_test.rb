require "test_helper"

class CustomerPrivacyTest < ActiveSupport::TestCase
  test "masked forms of name, email and phone" do
    c = Customer.new(name: "Tanya Sim", email: "tanya.sim.demo@example.com", phone: "+65 0000 1234")
    assert_equal "Tanya S.", c.display_name
    assert_equal "ta•••@example.com", c.masked_email
    assert_equal "•••• 1234", c.masked_phone
    assert_equal "Cher", Customer.new(name: "Cher").display_name
  end

  test "business names show in full; their contact details stay masked" do
    c = Customer.new(name: "Kopi & Co.", email: "orders@kopi.example.com", business: true)
    assert_equal "Kopi & Co.", c.display_name
    assert_equal "or•••@kopi.example.com", c.masked_email
  end
end
