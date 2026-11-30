class DeliverySlotsController < ApplicationController
  def index
    current = Production::Calendar.current_delivery_date
    @fridays = ((current - 14)..(current + 21)).step(7).to_a
    slots = DeliverySlot.where(date: (@fridays.first - 4)..(@fridays.last + 2)).order(:date, :kind)
    @slots_by_friday = slots.group_by(&:delivery_friday)
    @loads = @fridays.to_h { |f| [ f, Production::Demand.new(f).slot_loads.index_by { |l| l.slot.id } ] }
    @new_slot = DeliverySlot.new(date: Production::Calendar.next_open_delivery_date, kind: "pickup", window: "13:00-18:00", capacity_slabs: 120)
  end

  def create
    slot = DeliverySlot.new(slot_params)
    if slot.save
      redirect_to delivery_slots_path, notice: "Added #{slot.label}."
    else
      redirect_to delivery_slots_path, alert: slot.errors.full_messages.to_sentence
    end
  end

  def edit
    @slot = DeliverySlot.find(params[:id])
  end

  def update
    @slot = DeliverySlot.find(params[:id])
    if @slot.update(params.expect(delivery_slot: [ :capacity_slabs ]))
      @load = Production::Demand.new(@slot.delivery_friday).slot_loads.find { |l| l.slot.id == @slot.id }
      respond_to do |format|
        format.turbo_stream do
          render turbo_stream: [ turbo_stream.replace(helpers.dom_id(@slot), partial: "slot", locals: { slot: @slot, load: @load }),
                                 helpers.toast_stream("Capacity for #{@slot.label} set to #{@slot.capacity_slabs} slabs.") ]
        end
        format.html { redirect_to delivery_slots_path, notice: "Capacity updated." }
      end
    else
      render :edit, status: :unprocessable_entity
    end
  end

  private

  def slot_params = params.expect(delivery_slot: %i[date kind window capacity_slabs])
end
