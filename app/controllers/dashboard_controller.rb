class DashboardController < ApplicationController
  def show
    @friday = Production::Calendar.next_open_delivery_date
  end
end
