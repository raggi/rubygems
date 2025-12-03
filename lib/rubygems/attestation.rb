# frozen_string_literal: true

require_relative "security"

##
# Gem::Attestation provides extensible support for attestation verification.
#
# Attestation providers can be:
# - External gems with binaries following the protocol
# - Internal Ruby classes for bundled functionality
#
# Configuration is done via ~/.gemrc:
#
#   attestation:
#     enabled: true
#     providers:
#       - name: cooldown
#         internal: true
#         policy: not_bad
#       - name: sigstore
#         policy: require_good
#
# Protocol v1 for external providers:
# - Binary invoked with: rubygems-attestation-{name} --stdin v1
# - Input: Line-delimited checksums (SHA256:hex)
# - Output: Line-delimited JSON verdicts
#
# Each verdict JSON object must contain:
#   {
#     "checksum": "SHA256:abc123...",
#     "verdict": "good" | "unknown" | "bad",
#     "notes": "Optional explanation"
#   }

class Gem::Attestation
  VERSION = "1.0.0"
  PROTOCOL_VERSION = "v1"

  ##
  # Exception raised when attestation verification fails

  class VerificationError < Gem::Security::Exception
  end

  ##
  # Verifies a package using configured attestation providers
  #
  # @param package [Gem::Package] The package to verify
  # @param config [Hash] Attestation configuration
  # @return [Verifier::Result] Verification result
  # @raise [VerificationError] If verification fails

  def self.verify_package(package, config)
    return nil unless config && (config[:enabled] || config["enabled"])

    verifier = Verifier.from_config(config)
    result = verifier.verify_package(package)

    unless result.passed?
      raise VerificationError, result.failure_message
    end

    result
  end

  ##
  # Verifies checksums using configured attestation providers
  #
  # @param checksums [Array<String>] List of checksums to verify
  # @param config [Hash] Attestation configuration
  # @return [Verifier::Result] Verification result
  # @raise [VerificationError] If verification fails

  def self.verify_checksums(checksums, config)
    return nil unless config && (config[:enabled] || config["enabled"])

    verifier = Verifier.from_config(config)
    result = verifier.verify_checksums(checksums)

    unless result.passed?
      raise VerificationError, result.failure_message
    end

    result
  end

  ##
  # Lists all available attestation providers (both internal and external)
  #
  # @return [Array<Hash>] List of provider information

  def self.list_providers
    providers = []

    # Internal providers
    providers << {
      name: "cooldown",
      type: "internal",
      available: true,
      description: "Dependency cooldown strategy (24h delay)",
    }

    # Search for external providers in PATH
    binary_pattern = /^rubygems-attestation-(.+)$/

    ENV["PATH"].split(File::PATH_SEPARATOR).each do |dir|
      next unless File.directory?(dir)

      Dir.entries(dir).each do |file|
        if (match = binary_pattern.match(file))
          provider_name = match[1]
          path = File.join(dir, file)

          next unless File.executable?(path)

          # Avoid duplicates
          next if providers.any? { |p| p[:name] == provider_name }

          providers << {
            name: provider_name,
            type: "external",
            available: true,
            binary: path,
            description: "External attestation provider",
          }
        end
      end
    end

    providers
  end
end

require_relative "attestation/verdict"
require_relative "attestation/policy"
require_relative "attestation/provider"
require_relative "attestation/verifier"
require_relative "attestation/cooldown_provider"
