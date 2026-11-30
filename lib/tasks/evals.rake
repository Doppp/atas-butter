namespace :evals do
  desc "Score the agent against the rules on the eval set (27 cases) and record the results"
  task run: :environment do
    Catalog::Loader.call
    eval_run = Evals::Suite.call
    s = eval_run.summary
    puts format("%-9s %-58s %-26s %-26s %s", "case", "title", "expected", "actual", "result")
    eval_run.results.each do |r|
      puts format("%-9s %-58s %-26s %-26s %s", r["id"], r["title"].truncate(58), r["expected"], r["actual"] || r["error"], r["pass"] ? "PASS" : "FAIL")
    end
    puts
    puts "Passed #{s['passed']}/#{s['total']} · " + s["by_task"].map { |t, v| "#{t} #{v['passed']}/#{v['total']}" }.join(" · ")
    puts "Injected faults caught by the rules: #{s['faults_caught']}/#{s['faults_injected']} (#{s['fault_catch_rate']}%) · avg #{s['avg_ms']} ms/case"
    exit(1) unless s["passed"] == s["total"]
  end
end
