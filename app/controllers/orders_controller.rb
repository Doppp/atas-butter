class OrdersController < ApplicationController
  include Paginated

  def index
    scope = Order.includes(:customer, :delivery_slot).order(placed_at: :desc)
    scope = scope.where(status: params[:status]) if Order::STATUSES.include?(params[:status])
    scope = scope.where(channel: params[:channel]) if Order::CHANNELS.include?(params[:channel])
    if params[:week].present?
      scope = scope.for_delivery_date(Date.iso8601(params[:week])) rescue scope
    end
    if params[:q].present?
      q = "%#{Order.sanitize_sql_like(params[:q].strip)}%"
      scope = scope.joins(:customer).where("orders.number LIKE :q OR customers.name LIKE :q OR customers.email LIKE :q", q:)
    end
    @page = paginate(scope)
    @weeks = DeliverySlot.distinct.pluck(:date).map { |d| Production::Calendar.delivery_friday_for(d) }.uniq.sort.reverse
  end

  def show
    @order = Order.includes(line_items: [ :sku, { components: :sku } ]).find(params[:id])
  end

  # Full contact details, on request only. Each reveal is written to the log.
  def contact
    order = Order.includes(:customer).find(params[:id])
    Rails.logger.info("[privacy] contact details viewed for order #{order.number} at #{Time.current.iso8601}")
    render partial: "orders/contact", locals: { order:, revealed: true }
  end

  def new
    @slots = open_slots
    @form = default_form
  end

  def create
    @form = form_params
    result = place(@form)
    if result.ok?
      redirect_to order_path(result.order), notice: "Order #{result.order.number} placed: #{helpers.money(result.order.total_cents)}, due #{result.order.payment_due_at.strftime('%a %-d %b')}."
    else
      @slots = open_slots
      @errors = result.errors
      @quote = result.quote
      render :new, status: :unprocessable_entity
    end
  end

  # Live price and capacity preview for the new-order form (Turbo Stream).
  def quote
    form = form_params
    slot = DeliverySlot.find_by(id: form[:slot_id])
    @quote = Pricing::Quote.call(items: items_from(form), postcode: form[:postcode], fulfilment: slot&.kind || "delivery",
                                 promo_code: form[:promo_code], email: form[:email])
    @capacity = Production::Capacity.check(slot:, slabs: slabs_from(@quote)) if slot && @quote.lines.any?
    render turbo_stream: turbo_stream.replace("quote", partial: "orders/quote", locals: { quote: @quote, capacity: @capacity })
  end

  def mark_paid
    order = Order.find(params[:id])
    if order.pending_payment? || order.expired?
      order.update!(status: "paid", paid_at: Time.current)
      redirect_back_or_to order_path(order), notice: "#{order.number} marked as paid."
    else
      redirect_back_or_to order_path(order), alert: "#{order.number} is #{order.status.humanize.downcase}; only unpaid orders can be marked paid."
    end
  end

  def cancel
    order = Order.find(params[:id])
    if order.cancelled?
      redirect_back_or_to order_path(order), alert: "#{order.number} is already cancelled."
    else
      order.update!(status: "cancelled")
      redirect_back_or_to order_path(order), notice: "#{order.number} cancelled. Its slabs are released from the plan."
    end
  end

  private

  def open_slots
    from = Production::Calendar.next_open_delivery_date
    DeliverySlot.where(date: (from - 4)..(from + 23)).order(:date, :kind).presence ||
      [ DeliverySlot.find_or_create_by!(date: from, kind: "delivery", window: "14:00-19:00"),
        DeliverySlot.find_or_create_by!(date: from, kind: "pickup", window: "13:00-18:00") ]
  end

  def default_form = { channel: "manual", quantities: {}, box: {} }

  def form_params
    p = params.fetch(:order, {}).permit(:channel, :slot_id, :name, :email, :phone, :postcode, :promo_code, :override_reason,
                                        quantities: {}, box: {})
    p.to_h.symbolize_keys
  end

  def items_from(form)
    items = (form[:quantities] || {}).filter_map { |code, q| { sku: code, quantity: q.to_i } if q.to_i.positive? }
    box = (form[:box] || {}).transform_values(&:to_i).select { |_, q| q.positive? }
    items << { sku: "ABB", quantity: 1, components: box } if box.any?
    items
  end

  def slabs_from(quote)
    quote.lines.each_with_object(Hash.new(0)) do |l, acc|
      per = l.sku.box? ? l.components.to_h { |c, q| [ Sku.find_by!(code: c), q.to_i ] } : l.sku.fixed_slabs
      per.each { |s, q| acc[s] += q * l.quantity }
    end
  end

  def place(form)
    slot = DeliverySlot.find_by(id: form[:slot_id])
    return Orders::Place::Result.new(order: nil, quote: nil, capacity: nil, errors: [ "Choose a delivery or pickup slot" ]) unless slot
    channel = %w[manual b2b].include?(form[:channel]) ? form[:channel] : "manual"
    Orders::Place.call(customer: form.slice(:name, :email, :phone), slot:, items: items_from(form), channel:,
                       postcode: form[:postcode], promo_code: form[:promo_code], override_reason: form[:override_reason])
  end
end
