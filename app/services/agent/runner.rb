module Agent
  # Runs one task against the provider:
  #
  #   build prompt + context → provider.propose → parse → validate (rules)
  #     ok      → proposals (pending human approval)        status: succeeded
  #     bad     → retry with the errors as feedback, up to max_attempts
  #     all bad → rules-only fallback, flagged for a human   status: fallback
  #     crash   → nothing proposed                           status: failed
  #
  # Provider errors and timeouts are retried with exponential backoff.
  # Every attempt is recorded on the AgentRun.
  class Runner
    TASKS = {
      "production_plan" => "Agent::Tasks::ProductionPlan",
      "customer_message" => "Agent::Tasks::CustomerMessage",
      "anomaly_scan" => "Agent::Tasks::AnomalyScan"
    }.freeze

    def self.task_class(key) = TASKS.fetch(key.to_s).constantize

    def initialize(provider: Provider.build, max_attempts: Agent.config[:max_attempts], sleeper: nil)
      @provider = provider
      @max_attempts = max_attempts
      @sleeper = sleeper || ->(s) { sleep(s) if Agent.config[:simulate_latency] }
    end

    # Creates and runs synchronously. Background runs use AgentRunJob → #perform.
    def run(task_key, subject, purpose: "live", **options)
      perform(enqueue(task_key, subject, purpose:, **options))
    end

    def self.enqueue(task_key, subject, purpose: "live", **options)
      task = task_class(task_key).new(subject, **options)
      AgentRun.create!(task: task_key.to_s, provider: Agent.config[:provider], purpose:, subject:,
                       input: { "options" => options.stringify_keys, "context" => task.context }, prompt: task.prompt)
    end

    def enqueue(...) = self.class.enqueue(...)

    def perform(run)
      task = self.class.task_class(run.task).new(run.subject, **run.input.fetch("options", {}).symbolize_keys)
      run.update!(status: "running", started_at: Time.current, provider: @provider.name)
      context = run.input.fetch("context")
      attempts = []
      feedback = []

      @max_attempts.times do |i|
        attempt = { "n" => i + 1 }
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        begin
          response = @provider.propose(task: task.key, prompt: run.prompt, context:, attempt: i + 1, feedback:)
          attempt.merge!("latency_ms" => response.latency_ms, "fault" => response.meta[:fault], "raw" => response.raw.to_s.truncate(6000))
          output = task.parse(response.raw)
          errors, notes = task.validate(output)
          attempt["errors"] = errors
          attempts << attempt
          run.update!(attempts:)
          if errors.empty?
            return finish(run, task, output, attempts, notes:, status: "succeeded")
          end
          feedback = errors
        rescue Tasks::Base::ParseError => e
          attempts << attempt.merge("errors" => [ "Unparseable output: #{e.message}" ])
          feedback = attempts.last["errors"]
        rescue Provider::Error => e
          attempts << attempt.merge("latency_ms" => attempt["latency_ms"] || elapsed(started), "provider_error" => e.message,
                                    "fault" => (e.is_a?(Provider::Timeout) ? "timeout" : "provider_error"))
          @sleeper.call(0.2 * (2**i)) # backoff before retrying the provider
        end
        run.update!(attempts:)
      end

      output = task.fallback
      errors, notes = task.validate(output)
      raise "rules-only fallback failed validation: #{errors.join('; ')}" if errors.any?
      finish(run, task, output, attempts, notes: notes + [ "Provider failed #{@max_attempts} attempts; used the rules-only fallback. Needs a human check." ], status: "fallback")
    rescue StandardError => e
      run.update!(status: "failed", error: "#{e.class}: #{e.message}", attempts: attempts || [], finished_at: Time.current,
                  latency_ms: total_latency(attempts || []))
      run
    end

    private

    def finish(run, task, output, attempts, notes:, status:)
      ApplicationRecord.transaction do
        run.update!(status:, output:, attempts:, notes:, finished_at: Time.current, latency_ms: total_latency(attempts))
        task.propose!(run, output, from_fallback: status == "fallback")
      end
      run
    end

    def total_latency(attempts) = attempts.sum { |a| a["latency_ms"].to_i }
    def elapsed(started) = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round
  end
end
