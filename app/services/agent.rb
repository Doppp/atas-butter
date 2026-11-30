# The simulated AI ops agent: Agent::Provider (interface), Agent::MockProvider,
# Agent::Runner, Agent::Tasks::*, Agent::Decision. Settings live in config/agent.yml.
module Agent
  def self.config
    @config ||= Rails.application.config_for(:agent).deep_symbolize_keys
  end

  def self.reset_config! = @config = nil
end
