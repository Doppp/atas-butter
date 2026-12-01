# Quantities in messages people read: 138 not 138.0, 12.5 stays 12.5.
module Fmt
  module_function

  def qty(value) = value.to_f.round(1).to_s.delete_suffix(".0")
end
