# frozen_string_literal: true

class Gem::Attestation
  ##
  # Coordinates verification across multiple attestation providers
  #
  # The Verifier:
  # 1. Collects checksums from gem packages
  # 2. Invokes all configured providers
  # 3. Evaluates verdicts against each provider's policy
  # 4. Returns aggregated results

  class Verifier
    ##
    # Result of attestation verification across all providers

    class Result
      attr_reader :provider_results

      def initialize
        @provider_results = []
      end

      def add_provider_result(provider_name, verdict, policy, passed, message = nil)
        @provider_results << {
          provider: provider_name,
          verdict: verdict,
          policy: policy,
          passed: passed,
          message: message,
        }
      end

      ##
      # @return [Boolean] True if all provider policies passed

      def passed?
        @provider_results.all? { |r| r[:passed] }
      end

      ##
      # @return [String] Human-readable summary of results

      def summary
        lines = ["Attestation verification results:"]
        @provider_results.each do |result|
          status = result[:passed] ? "✓" : "✗"
          line = "  #{status} #{result[:provider]}: #{result[:verdict].verdict}"
          line += " (#{result[:verdict].notes})" if result[:verdict].notes
          line += " - #{result[:message]}" if result[:message]
          lines << line
        end
        lines.join("\n")
      end

      ##
      # @return [String] Error message for failed verification

      def failure_message
        failed = @provider_results.reject { |r| r[:passed] }
        return "All attestation checks passed" if failed.empty?

        lines = ["Attestation verification failed:"]
        failed.each do |result|
          lines << "  #{result[:provider]}: #{result[:message]}"
        end
        lines << ""
        lines << summary
        lines.join("\n")
      end
    end

    attr_reader :providers

    ##
    # Creates a new Verifier
    #
    # @param providers [Array<Provider>] List of providers to use for verification

    def initialize(providers:)
      @providers = providers
    end

    ##
    # Verifies a gem package against all configured providers
    #
    # @param package [Gem::Package] The package to verify
    # @return [Result] Verification result

    def verify_package(package)
      checksum = package.attestation_checksum
      verify_checksums([checksum])
    end

    ##
    # Verifies a list of checksums against all configured providers
    #
    # @param checksums [Array<String>] List of checksums to verify
    # @return [Result] Verification result

    def verify_checksums(checksums)
      result = Result.new

      if @providers.empty?
        return result
      end

      @providers.each do |provider|
        unless provider.available?
          result.add_provider_result(
            provider.name,
            nil,
            provider.policy,
            false,
            "Provider not available"
          )
          next
        end

        verdicts = provider.verify(checksums)

        # For single checksum verification, check the first (and only) verdict
        verdict = verdicts.first

        passed = provider.policy.evaluate(verdict)
        message = passed ? nil : provider.policy.failure_message(verdict)

        result.add_provider_result(
          provider.name,
          verdict,
          provider.policy,
          passed,
          message
        )
      end

      result
    end

    ##
    # Creates a Verifier from configuration
    #
    # @param config [Hash] Attestation configuration hash
    # @return [Verifier]

    def self.from_config(config)
      return new(providers: []) unless config

      provider_configs = config[:providers] || config["providers"] || []

      providers = provider_configs.map do |provider_config|
        name = provider_config[:name] || provider_config["name"]
        policy_type = provider_config[:policy] || provider_config["policy"]
        binary_path = provider_config[:binary] || provider_config["binary"]
        is_internal = provider_config[:internal] || provider_config["internal"]
        timeout = provider_config[:timeout] || provider_config["timeout"]

        policy = Policy.new(name: name, policy_type: policy_type)

        internal_class = nil
        if is_internal
          internal_class = resolve_internal_provider(name)
        end

        Provider.new(
          name: name,
          policy: policy,
          binary_path: binary_path,
          internal_class: internal_class,
          timeout: timeout || Provider::DEFAULT_TIMEOUT
        )
      end

      new(providers: providers)
    end

    def self.resolve_internal_provider(name)
      case name
      when "cooldown"
        require_relative "cooldown_provider"
        CooldownProvider
      else
        nil
      end
    end
  end
end
