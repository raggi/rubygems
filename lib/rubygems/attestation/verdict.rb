# frozen_string_literal: true

class Gem::Attestation
  ##
  # Represents the verdict from an attestation provider for a specific gem checksum.
  #
  # A verdict contains:
  # - checksum: The gem file checksum that was verified
  # - verdict: One of :good, :unknown, or :bad
  # - notes: Optional human-readable explanation

  class Verdict
    VALID_VERDICTS = [:good, :unknown, :bad].freeze

    attr_reader :checksum, :verdict, :notes, :metadata

    ##
    # Creates a new Verdict instance
    #
    # @param checksum [String] The checksum this verdict applies to (e.g., "SHA256:abc123...")
    # @param verdict [Symbol, String] One of :good, :unknown, or :bad
    # @param notes [String, nil] Optional human-readable explanation
    # @param metadata [Hash, nil] Optional provider-specific metadata

    def initialize(checksum:, verdict:, notes: nil, metadata: nil)
      @checksum = checksum
      @verdict = normalize_verdict(verdict)
      @notes = notes
      @metadata = metadata || {}

      validate!
    end

    ##
    # Creates a Verdict from a JSON hash (as returned by provider)
    #
    # @param json [Hash] Hash containing checksum, verdict, and optionally notes/metadata
    # @return [Verdict]

    def self.from_json(json)
      new(
        checksum: json["checksum"] || json[:checksum],
        verdict: json["verdict"] || json[:verdict],
        notes: json["notes"] || json[:notes],
        metadata: json["metadata"] || json[:metadata]
      )
    end

    ##
    # @return [Boolean] True if verdict is :good

    def good?
      @verdict == :good
    end

    ##
    # @return [Boolean] True if verdict is :unknown

    def unknown?
      @verdict == :unknown
    end

    ##
    # @return [Boolean] True if verdict is :bad

    def bad?
      @verdict == :bad
    end

    ##
    # Converts the verdict to a hash suitable for JSON serialization
    #
    # @return [Hash]

    def to_h
      {
        checksum: @checksum,
        verdict: @verdict.to_s,
        notes: @notes,
        metadata: @metadata,
      }.compact
    end

    ##
    # String representation for display

    def to_s
      str = "#{@checksum}: #{@verdict}"
      str += " (#{@notes})" if @notes
      str
    end

    def inspect
      "#<#{self.class} checksum=#{@checksum.inspect} verdict=#{@verdict.inspect} notes=#{@notes.inspect}>"
    end

    private

    def normalize_verdict(verdict)
      verdict_sym = verdict.to_s.downcase.to_sym
      unless VALID_VERDICTS.include?(verdict_sym)
        raise ArgumentError, "Invalid verdict: #{verdict.inspect}. Must be one of #{VALID_VERDICTS.inspect}"
      end
      verdict_sym
    end

    def validate!
      raise ArgumentError, "checksum cannot be nil or empty" if @checksum.nil? || @checksum.empty?
      raise ArgumentError, "verdict must be one of #{VALID_VERDICTS.inspect}" unless VALID_VERDICTS.include?(@verdict)
    end
  end
end
