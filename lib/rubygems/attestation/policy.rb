# frozen_string_literal: true

class Gem::Attestation
  ##
  # Evaluates verdicts against policy requirements
  #
  # Two policy types are supported:
  # - "not_bad": Allows :good and :unknown, blocks :bad
  # - "require_good": Only allows :good, blocks :unknown and :bad

  class Policy
    VALID_POLICIES = ["not_bad", "require_good"].freeze

    attr_reader :name, :policy_type

    ##
    # Creates a new Policy instance
    #
    # @param name [String] The provider name this policy applies to
    # @param policy_type [String] The policy type ("not_bad" or "require_good")

    def initialize(name:, policy_type:)
      @name = name
      @policy_type = policy_type

      validate!
    end

    ##
    # Evaluates a verdict against this policy
    #
    # @param verdict [Verdict] The verdict to evaluate
    # @return [Boolean] True if the verdict satisfies the policy

    def evaluate(verdict)
      case @policy_type
      when "not_bad"
        !verdict.bad?
      when "require_good"
        verdict.good?
      else
        false
      end
    end

    ##
    # Returns a human-readable explanation of why a verdict failed the policy
    #
    # @param verdict [Verdict] The verdict that failed
    # @return [String] Explanation message

    def failure_message(verdict)
      case @policy_type
      when "not_bad"
        "Verdict is 'bad' but policy requires 'not_bad'"
      when "require_good"
        if verdict.bad?
          "Verdict is 'bad' but policy requires 'good'"
        else
          "Verdict is 'unknown' but policy requires 'good'"
        end
      else
        "Unknown policy failure"
      end
    end

    ##
    # @return [String] Human-readable description of the policy

    def description
      case @policy_type
      when "not_bad"
        "Allows 'good' and 'unknown', blocks 'bad'"
      when "require_good"
        "Requires 'good', blocks 'unknown' and 'bad'"
      else
        "Unknown policy"
      end
    end

    def to_s
      "Policy[#{@name}:#{@policy_type}]"
    end

    def inspect
      "#<#{self.class} name=#{@name.inspect} policy_type=#{@policy_type.inspect}>"
    end

    private

    def validate!
      raise ArgumentError, "name cannot be nil or empty" if @name.nil? || @name.empty?
      unless VALID_POLICIES.include?(@policy_type)
        raise ArgumentError, "Invalid policy type: #{@policy_type.inspect}. Must be one of #{VALID_POLICIES.inspect}"
      end
    end
  end
end
