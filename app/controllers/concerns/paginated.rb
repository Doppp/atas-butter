# Minimal offset pagination (no gem): page numbers from ?page=, fixed page size.
module Paginated
  extend ActiveSupport::Concern

  Page = Data.define(:records, :page, :per, :total) do
    def pages = [ (total.to_f / per).ceil, 1 ].max
    def prev? = page > 1
    def next? = page < pages
    def range = total.zero? ? "0" : "#{(page - 1) * per + 1}–#{[ page * per, total ].min}"
  end

  def paginate(scope, per: 25)
    total = scope.count
    page = params[:page].to_i.clamp(1, [ (total.to_f / per).ceil, 1 ].max)
    Page.new(records: scope.offset((page - 1) * per).limit(per), page:, per:, total:)
  end
end
