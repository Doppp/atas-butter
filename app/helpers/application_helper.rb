module ApplicationHelper
  NAV = [
    { title: nil, items: [ { label: "Dashboard", route: :root, icon: :home, match: %w[dashboard] } ] },
    { title: "Operations", items: [
      { label: "Orders", route: :orders, icon: :receipt, match: %w[orders imports] },
      { label: "Delivery Slots", route: :delivery_slots, icon: :calendar, match: %w[delivery_slots] },
      { label: "Production Plan", route: :production_weeks, icon: :beaker, match: %w[production_weeks] },
      { label: "Messages", route: :messages, icon: :chat, match: %w[messages] }
    ] },
    { title: "Agent", items: [
      { label: "Anomalies", route: :anomalies, icon: :flag, match: %w[anomalies] },
      { label: "Approvals", route: :approvals, icon: :check, match: %w[approvals], count: -> { Proposal.pending.count } },
      { label: "Agent Runs", route: :agent_runs, icon: :bolt, match: %w[agent_runs failures] },
      { label: "Evals", route: :evals, icon: :chart, match: %w[evals] }
    ] }
  ].freeze

  # Only sections whose routes exist yet are shown.
  def nav_sections
    NAV.map do |section|
      items = section[:items].filter_map do |item|
        helper = :"#{item[:route]}_path"
        next unless respond_to?(helper)
        item.merge(path: public_send(helper), count: item[:count]&.call)
      end
      section.merge(items:)
    end.reject { |s| s[:items].empty? }
  end

  def nav_active?(item) = item[:match].include?(controller_name)

  # Collapsed sidebar is a per-viewer preference kept in a cookie (set by sidebar_controller.js).
  def sidebar_collapsed? = cookies[:sidebar] == "collapsed"

  ICONS = {
    home: "M3 10.5 12 3l9 7.5V20a1 1 0 0 1-1 1h-5v-6H9v6H4a1 1 0 0 1-1-1v-9.5Z",
    receipt: "M6 3h12v18l-3-2-3 2-3-2-3 2V3Zm3 5h6M9 12h6M9 16h4",
    calendar: "M4 6h16v14H4V6Zm0 4h16M8 3v4m8-4v4",
    beaker: "M9 3h6M10 3v6l-5 9a2 2 0 0 0 1.8 3h10.4a2 2 0 0 0 1.8-3l-5-9V3M7 15h10",
    chat: "M4 5h16v11H8l-4 4V5Z",
    flag: "M5 21V4m0 0h11l-2 4 2 4H5",
    check: "M4 12.5 9 17.5 20 6.5",
    bolt: "M13 3 5 14h6l-1 7 8-11h-6l1-7Z",
    chart: "M4 20V10m6 10V4m6 16v-7m4 7H2",
    upload: "M12 16V4m0 0-4 4m4-4 4 4M4 16v4h16v-4",
    arrow_left: "M15 6l-6 6 6 6",
    arrow_right: "M9 6l6 6-6 6",
    alert: "M12 4 2.5 20h19L12 4Zm0 6v4m0 3v.5",
    box: "M3 7.5 12 3l9 4.5v9L12 21l-9-4.5v-9Zm0 0L12 12m0 0 9-4.5M12 12v9",
    sparkles: "M12 3v4m0 10v4M3 12h4m10 0h4M6 6l2.5 2.5M15.5 15.5 18 18M18 6l-2.5 2.5M8.5 15.5 6 18",
    sidebar: "M4 5h16v14H4V5Zm5 0v14"
  }.freeze

  def icon(name, **opts)
    tag.svg(viewBox: "0 0 24 24", fill: "none", stroke: "currentColor", "stroke-width": 1.75,
            "stroke-linecap": "round", "stroke-linejoin": "round", "aria-hidden": true, **opts) do
      tag.path(d: ICONS.fetch(name))
    end
  end

  # An "i" in a circle that explains something on hover or keyboard focus.
  # The text is also linked to the button for screen readers (aria-describedby).
  def info_tip(text, label:)
    id = "tip-#{label.parameterize}"
    tag.span(class: "tip relative inline-flex align-middle", data: { controller: "tooltip", action: "mouseenter->tooltip#show focusin->tooltip#show keydown->tooltip#dismiss" }) do
      safe_join([
        tag.button(type: "button", class: "inline-flex size-4 items-center justify-center rounded-full text-stone-500 hover:text-ink focus-visible:text-ink",
                   aria: { label: "About #{label}", describedby: id }) do
          tag.svg(viewBox: "0 0 20 20", fill: "currentColor", class: "size-4", "aria-hidden": true) do
            tag.path("fill-rule": "evenodd", "clip-rule": "evenodd",
                     d: "M10 18a8 8 0 1 0 0-16 8 8 0 0 0 0 16Zm.75-11.25a.75.75 0 1 1-1.5 0 .75.75 0 0 1 1.5 0ZM9 9.25a.75.75 0 0 1 .75-.75h.5a.75.75 0 0 1 .75.75v4.5h.25a.75.75 0 0 1 0 1.5h-2.5a.75.75 0 0 1 0-1.5H9.5V10h-.25A.75.75 0 0 1 9 9.25Z")
          end
        end,
        tag.span(text, id:, role: "tooltip", class: "tip-bubble", data: { tooltip_target: "tip" })
      ])
    end
  end

  def channel_label(channel) = channel.to_s == "b2b" ? "B2B" : channel.to_s.humanize

  def money(cents) = number_to_currency(cents.to_i / 100.0, unit: "$", precision: 2)

  # Quantities for people: 1.25 kg, 340 g, 4.5 g, 2.9 blocks, "–" for zero.
  def grams(value, unit = "g")
    v = value.to_f
    return "–" if v.zero?
    return "#{number_with_precision(v / 1000, precision: 2, strip_insignificant_zeros: true)} kg" if unit == "g" && v.abs >= 1000
    precision = v.abs >= 100 || v == v.round ? 0 : (unit == "block" || v.abs >= 10 ? 1 : 2)
    shown = number_with_precision(v, precision:, delimiter: ",", strip_insignificant_zeros: true)
    unit = unit.pluralize if unit == "block" && v != 1
    "#{shown} #{unit}"
  end

  def day(date, format = "%a %-d %b") = date.respond_to?(:strftime) ? date.strftime(format) : Date.iso8601(date.to_s).strftime(format)

  STATUS_BADGES = {
    "paid" => "badge-green", "pending_payment" => "badge-accent", "cancelled" => "badge-neutral",
    "expired" => "badge-red", "refunded" => "badge-neutral",
    "draft" => "badge-neutral", "approved" => "badge-green", "in_production" => "badge-blue", "done" => "badge-neutral",
    "pending" => "badge-accent", "rejected" => "badge-red", "succeeded" => "badge-green", "failed" => "badge-red",
    "fallback" => "badge-accent", "running" => "badge-blue", "queued" => "badge-neutral", "sent" => "badge-blue",
    "open" => "badge-accent", "resolved" => "badge-green", "dismissed" => "badge-neutral",
    "high" => "badge-red", "medium" => "badge-accent", "low" => "badge-neutral", "info" => "badge-blue"
  }.freeze

  def status_badge(status, label: nil)
    tag.span((label || status.to_s.humanize), class: STATUS_BADGES.fetch(status.to_s, "badge-neutral"))
  end

  # back: [label, path] adds a small "← Orders" link above the title on detail pages.
  def page_header(title, subtitle = nil, back: nil, &actions)
    content_for(:title, title)
    tag.header(class: "mb-8 flex flex-wrap items-end justify-between gap-4") do
      back_link = back && link_to(back.last, class: "mb-2 inline-flex items-center gap-1 text-sm text-muted hover:text-ink") do
        safe_join([ icon(:arrow_left, class: "size-4"), back.first ])
      end
      safe_join([
        tag.div { safe_join([ back_link, tag.h1(title), (tag.p(subtitle, class: "mt-1 text-sm text-muted") if subtitle) ].compact) },
        (tag.div(class: "flex items-center gap-2", &actions) if actions)
      ].compact)
    end
  end

  def toast_stream(message, type: :notice)
    turbo_stream.append("toasts", partial: "shared/toast", locals: { type:, message: })
  end

  def run_subject_label(run)
    case run.subject
    when ProductionWeek then "Week of #{run.subject.delivery_date.strftime('%-d %b')}"
    when Order then "#{run.subject.number} · #{run.input.dig('options', 'kind').to_s.humanize}"
    else "–"
    end
  end

  def pretty_json(raw)
    JSON.pretty_generate(JSON.parse(raw))
  rescue JSON::ParserError, TypeError
    raw
  end
end
