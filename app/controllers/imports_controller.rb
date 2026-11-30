class ImportsController < ApplicationController
  IMPORTERS = {
    "shopify_csv" => ->(file) { Imports::ShopifyCsv.call(file.read, filename: file.original_filename) },
    "shopify_json" => ->(file) { Imports::ShopifyJson.call(file.read, filename: file.original_filename) },
    "google_form_csv" => ->(file) { Imports::GoogleFormCsv.call(file.read, filename: file.original_filename) }
  }.freeze

  def index
    @batches = ImportBatch.order(created_at: :desc).limit(20)
  end

  def show
    @batch = ImportBatch.find(params[:id])
  end

  def create
    file = params[:file]
    importer = IMPORTERS[params[:format_type]]
    return redirect_to(imports_path, alert: "Choose a file and its format.") unless file.respond_to?(:read) && importer
    batch = importer.call(file)
    redirect_to import_path(batch), notice: summary(batch)
  rescue Imports::ShopifyOrders::Error, CSV::MalformedCSVError => e
    redirect_to imports_path, alert: "Couldn't read that file: #{e.message}"
  end

  # Runs a generated sample file through the real importer.
  def sample
    batch =
      if params[:kind] == "google_form_csv"
        Imports::GoogleFormCsv.call(Demo::Samples.google_form_csv, filename: "sample-google-form.csv")
      else
        Imports::ShopifyCsv.call(Demo::Samples.shopify_csv, filename: "sample-shopify-orders.csv")
      end
    redirect_to import_path(batch), notice: summary(batch)
  end

  def download_sample
    csv = params[:kind] == "google_form_csv" ? Demo::Samples.google_form_csv : Demo::Samples.shopify_csv
    send_data csv, filename: "sample-#{params[:kind].dasherize}.csv", type: "text/csv"
  end

  def reset_demo
    Demo::Generator.call
    redirect_to root_path, notice: "Demo data regenerated: #{Order.count} synthetic orders across #{ProductionWeek.count} weeks."
  end

  private

  def summary(batch)
    "Imported #{batch.created_count} of #{batch.rows_count} rows" +
      (batch.skipped_count.positive? ? ", #{batch.skipped_count} already imported" : "") +
      (batch.row_errors.any? ? ", #{batch.row_errors.size} with errors" : "") + "."
  end
end
