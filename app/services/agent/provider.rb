module Agent
  # Every model provider implements #propose and returns raw text, the way an LLM
  # API does. Tasks parse and validate that text; nothing trusts it directly.
  #
  # To plug in a real model, add a class implementing #propose that sends `prompt`
  # (plus `context` as JSON) to the API and returns Response.new(raw: text, ...),
  # then set `provider:` in config/agent.yml. See README "Plugging in a real LLM".
  class Provider
    Response = Data.define(:raw, :latency_ms, :meta)

    class Error < StandardError
      attr_reader :latency_ms

      def initialize(message = nil, latency_ms: nil)
        super(message)
        @latency_ms = latency_ms
      end
    end
    class Timeout < Error; end

    def self.build(config = Agent.config)
      case config[:provider]
      when "mock" then MockProvider.new(**config.slice(:fault_rate, :latency_ms, :simulate_latency, :seed, :timeout_ms))
      else raise ArgumentError, "unknown agent provider #{config[:provider].inspect} (only 'mock' is built)"
      end
    end

    def name = self.class.name.demodulize.underscore.delete_suffix("_provider")

    # task: Symbol, prompt: String, context: Hash, attempt: Integer (1-based),
    # feedback: Array<String> of errors from the previous attempt.
    def propose(task:, prompt:, context:, attempt:, feedback: [])
      raise NotImplementedError
    end
  end
end
