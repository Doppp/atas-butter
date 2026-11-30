require "active_support/testing/time_helpers"

module Evals
  # Runs every case against the MockProvider with its scripted behaviour and scores
  # the result against the rules:
  #   pass             final status, number of caught faulty attempts, and checks all match
  #   fault catch rate faulty attempts the rules rejected / faulty attempts injected
  #   final accuracy   cases whose final output was correct (the safety net held)
  # Each case runs in its own rolled-back transaction, so evals never touch real data.
  class Suite
    include ActiveSupport::Testing::TimeHelpers

    def self.call(eval_run = EvalRun.create!(started_at: Time.current)) = new.call(eval_run)

    def call(eval_run)
      results = Cases.all.map { |kase| run_case(kase) }
      eval_run.update!(status: "finished", results:, summary: summarise(results), finished_at: Time.current)
      eval_run
    rescue StandardError => e
      eval_run.update!(status: "failed", summary: { "error" => "#{e.class}: #{e.message}" }, finished_at: Time.current)
      raise
    end

    private

    WORLD_TABLES = [ Proposal, AgentRun, Message, Anomaly, ButterAllocation, ButterLot, ProductionWeek, LineItemComponent,
                     LineItem, Order, ImportBatch, DeliverySlot, PromoEligibility, Customer ].freeze

    def wipe! = WORLD_TABLES.each(&:delete_all)

    def run_case(kase)
      result = nil
      travel_to(World::NOW) do
        ApplicationRecord.transaction do
          wipe!                                   # start each case from an empty world (rolled back after)
          world = World.new
          world.public_send(kase.setup) if kase.setup
          subject = kase.subject.call(world)
          options = kase.options.respond_to?(:call) ? kase.options.call(subject) : kase.options
          started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
          provider = Agent::MockProvider.new(script: kase.script, simulate_latency: false)
          run = Agent::Runner.new(provider:, sleeper: ->(_) { }).run(kase.task, subject, purpose: "eval", **options)
          result = score(kase, run, ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round)
          raise ActiveRecord::Rollback
        end
      end
      result
    rescue StandardError => e
      { "id" => kase.id, "task" => kase.task.to_s, "title" => kase.title, "pass" => false, "error" => "#{e.class}: #{e.message}" }
    end

    def score(kase, run, ms)
      injected = run.attempts.count { |a| a["fault"].present? }
      caught = run.attempts.count { |a| a["errors"].present? || a["provider_error"].present? }
      # Faults handled by rule notes (false positives dropped, misses added) count as caught too.
      noted = run.notes.any? { |n| n.start_with?("Rejected by rules", "Added by rules") }
      faulty_caught = run.attempts.count { |a| a["fault"].present? && (a["errors"].present? || a["provider_error"].present? || noted) }
      check_ok = kase.expect[:check] ? !!kase.expect[:check].call(run) : true
      status_ok = run.status == kase.expect[:outcome]
      caught_ok = caught == kase.expect[:caught]
      {
        "id" => kase.id, "task" => kase.task.to_s, "title" => kase.title, "pass" => status_ok && caught_ok && check_ok,
        "expected" => "#{kase.expect[:outcome]}, #{kase.expect[:caught]} caught", "actual" => "#{run.status}, #{caught} caught",
        "check" => kase.expect[:check] ? check_ok : nil, "attempts" => run.attempts.size,
        "faults_injected" => injected, "faults_caught" => faulty_caught, "ms" => ms,
        "errors" => run.attempts.flat_map { |a| Array(a["errors"]) + [ a["provider_error"] ].compact }.first(3),
        "notes" => run.notes.first(3)
      }
    end

    def summarise(results)
      by_task = results.group_by { |r| r["task"] }.transform_values { |rs| { "passed" => rs.count { |r| r["pass"] }, "total" => rs.size } }
      injected = results.sum { |r| r["faults_injected"].to_i }
      caught = results.sum { |r| r["faults_caught"].to_i }
      {
        "passed" => results.count { |r| r["pass"] }, "total" => results.size, "by_task" => by_task,
        "faults_injected" => injected, "faults_caught" => caught,
        "fault_catch_rate" => injected.zero? ? nil : (100.0 * caught / injected).round(1),
        "avg_ms" => (results.sum { |r| r["ms"].to_i } / [ results.size, 1 ].max)
      }
    end
  end
end
