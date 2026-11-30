module Agent
  # Queues agent runs in bulk (one run per order) for the Messages page.
  module Batch
    def self.reminders(friday)
      orders = Order.for_delivery_date(friday).where(status: "paid")
                    .where.not(id: Message.where(kind: "reminder", status: %w[draft approved sent]).select(:order_id))
      orders.map { |o| queue(:customer_message, o, kind: "reminder") }
    end

    def self.payment_chasers(now: Time.current)
      orders = Order.where(status: "pending_payment").where(payment_due_at: ...now)
                    .where.not(id: Message.where(kind: "payment_chaser", status: %w[draft approved sent]).select(:order_id))
      orders.map { |o| queue(:customer_message, o, kind: "payment_chaser") }
    end

    def self.queue(task, subject, **options)
      run = Runner.enqueue(task, subject, **options)
      AgentRunJob.perform_later(run.id)
      run
    end
  end
end
