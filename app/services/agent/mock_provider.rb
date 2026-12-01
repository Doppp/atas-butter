module Agent
  # Deterministic stand-in for an LLM. It produces realistic proposals from the
  # data and templates, and at `fault_rate` it deliberately gets something wrong,
  # so the validators, retries and fallbacks are exercised. A real model would
  # also make these mistakes.
  #
  # The same task, context and attempt always give the same output (seeded RNG),
  # which makes runs reproducible and evals stable. Each fault is recorded in
  # meta[:fault] so the run log can show it was injected.
  #
  # On a retry the provider sees the previous errors (`feedback`) and faults less
  # often, as a model would when re-prompted with its errors.
  class MockProvider < Provider
    GENERATORS = {
      production_plan: "Agent::Mock::ProductionPlan",
      customer_message: "Agent::Mock::CustomerMessage",
      anomaly_scan: "Agent::Mock::AnomalyScan"
    }.freeze
    TRANSPORT_FAULTS = %i[timeout provider_error].freeze

    attr_reader :fault_rate

    # script: optional Array of faults per attempt (nil = behave well), for tests and evals.
    def initialize(fault_rate: 0.3, latency_ms: [ 350, 1800 ], simulate_latency: false, seed: 2023, timeout_ms: 2500, script: nil)
      @fault_rate = fault_rate.to_f
      @latency = Range.new(*latency_ms)
      @simulate_latency = simulate_latency
      @seed = seed
      @timeout_ms = timeout_ms
      @script = script
    end

    def propose(task:, prompt:, context:, attempt:, feedback: [])
      rng = Random.new(Zlib.crc32([ @seed, task, context.to_json, attempt ].join("|")))
      generator = GENERATORS.fetch(task.to_sym).constantize.new(context, rng)
      fault = choose_fault(rng, generator, attempt)
      latency = fault == :timeout ? @timeout_ms + rng.rand(400..1200) : rng.rand(@latency)
      sleep([ latency, @timeout_ms ].min / 1000.0) if @simulate_latency

      # A timeout costs the full wait before the client gives up; an overloaded upstream fails fast.
      raise Timeout.new("no response within #{@timeout_ms} ms (simulated)", latency_ms: @timeout_ms) if fault == :timeout
      raise Error.new("503 upstream overloaded (simulated)", latency_ms: rng.rand(40..120)) if fault == :provider_error

      Response.new(raw: generator.generate(fault:), latency_ms: latency, meta: { fault: fault&.to_s })
    end

    private

    def choose_fault(rng, generator, attempt)
      return @script[attempt - 1]&.to_sym if @script
      rate = @fault_rate / (2**(attempt - 1))   # re-prompting with errors helps
      return nil unless rng.rand < rate
      (generator.class::FAULTS + TRANSPORT_FAULTS).sample(random: rng)
    end
  end
end
