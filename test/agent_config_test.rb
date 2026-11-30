require "test_helper"

# Regression: Agent.config used to live in agent/provider.rb, so it was undefined
# until something autoloaded Agent::Provider (it worked in tests, failed in the app).
class AgentConfigTest < ActiveSupport::TestCase
  test "Agent.config is defined by the namespace itself" do
    assert_equal "app/services/agent.rb", Agent.method(:config).source_location.first.delete_prefix("#{Rails.root}/")
    assert_equal "mock", Agent.config[:provider]
  end
end
