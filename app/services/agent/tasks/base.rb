module Agent
  module Tasks
    # A task turns a subject (week, order) into a prompt and context, validates the
    # provider's raw output against the deterministic rules, offers a rules-only
    # fallback, and turns accepted output into proposals awaiting approval.
    class Base
      ParseError = Class.new(StandardError)

      attr_reader :subject, :options

      def self.key = name.demodulize.underscore.to_sym

      def initialize(subject, **options)
        @subject = subject
        @options = options
      end

      def key = self.class.key
      def context = raise(NotImplementedError)
      def prompt = raise(NotImplementedError)

      # Raw text → Hash. Raises ParseError for anything that isn't the expected JSON object.
      def parse(raw)
        json = raw.to_s[/\{.*\}/m] or raise ParseError, "no JSON object in the response"
        data = JSON.parse(json)
        raise ParseError, "expected a JSON object" unless data.is_a?(Hash)
        data
      rescue JSON::ParserError => e
        raise ParseError, "malformed JSON: #{e.message.lines.first.strip.truncate(120)}"
      end

      # Returns [ errors, notes ]. Errors reject the output (retry); notes are informational.
      def validate(output) = raise(NotImplementedError)

      # Deterministic output from the rules alone, used when the provider keeps failing.
      def fallback = raise(NotImplementedError)

      # Creates Proposal records for accepted output. Returns them.
      def propose!(run, output, from_fallback:) = raise(NotImplementedError)

      # Called when a human approves a proposal.
      def self.apply!(proposal, by:) = raise(NotImplementedError)

      # Called when a human rejects a proposal.
      def self.discard!(proposal) = nil

      private

      def money(cents) = format("$%.2f", cents.to_i / 100.0)
    end
  end
end
