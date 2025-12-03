# frozen_string_literal: true

require_relative "helper"
require "rubygems/attestation"

class TestGemAttestationVerifier < Gem::TestCase
  def setup
    super

    @good_provider_class = Class.new do
      def self.verify(checksums)
        checksums.map do |checksum|
          Gem::Attestation::Verdict.new(
            checksum: checksum,
            verdict: :good,
            notes: "Provider check passed"
          )
        end
      end
    end

    @unknown_provider_class = Class.new do
      def self.verify(checksums)
        checksums.map do |checksum|
          Gem::Attestation::Verdict.new(
            checksum: checksum,
            verdict: :unknown,
            notes: "No data available"
          )
        end
      end
    end

    @bad_provider_class = Class.new do
      def self.verify(checksums)
        checksums.map do |checksum|
          Gem::Attestation::Verdict.new(
            checksum: checksum,
            verdict: :bad,
            notes: "Verification failed"
          )
        end
      end
    end
  end

  def test_verify_checksums_with_no_providers
    verifier = Gem::Attestation::Verifier.new(providers: [])

    result = verifier.verify_checksums(["SHA256:abc123"])

    assert result.passed?
  end

  def test_verify_checksums_with_good_provider_and_not_bad_policy
    policy = Gem::Attestation::Policy.new(name: "test", policy_type: "not_bad")
    provider = Gem::Attestation::Provider.new(
      name: "test",
      policy: policy,
      internal_class: @good_provider_class
    )

    verifier = Gem::Attestation::Verifier.new(providers: [provider])
    result = verifier.verify_checksums(["SHA256:abc123"])

    assert result.passed?
  end

  def test_verify_checksums_with_unknown_provider_and_not_bad_policy
    policy = Gem::Attestation::Policy.new(name: "test", policy_type: "not_bad")
    provider = Gem::Attestation::Provider.new(
      name: "test",
      policy: policy,
      internal_class: @unknown_provider_class
    )

    verifier = Gem::Attestation::Verifier.new(providers: [provider])
    result = verifier.verify_checksums(["SHA256:abc123"])

    assert result.passed?
  end

  def test_verify_checksums_with_bad_provider_and_not_bad_policy
    policy = Gem::Attestation::Policy.new(name: "test", policy_type: "not_bad")
    provider = Gem::Attestation::Provider.new(
      name: "test",
      policy: policy,
      internal_class: @bad_provider_class
    )

    verifier = Gem::Attestation::Verifier.new(providers: [provider])
    result = verifier.verify_checksums(["SHA256:abc123"])

    refute result.passed?
  end

  def test_verify_checksums_with_unknown_provider_and_require_good_policy
    policy = Gem::Attestation::Policy.new(name: "test", policy_type: "require_good")
    provider = Gem::Attestation::Provider.new(
      name: "test",
      policy: policy,
      internal_class: @unknown_provider_class
    )

    verifier = Gem::Attestation::Verifier.new(providers: [provider])
    result = verifier.verify_checksums(["SHA256:abc123"])

    refute result.passed?
  end

  def test_verify_checksums_with_multiple_providers
    policy1 = Gem::Attestation::Policy.new(name: "provider1", policy_type: "not_bad")
    provider1 = Gem::Attestation::Provider.new(
      name: "provider1",
      policy: policy1,
      internal_class: @good_provider_class
    )

    policy2 = Gem::Attestation::Policy.new(name: "provider2", policy_type: "require_good")
    provider2 = Gem::Attestation::Provider.new(
      name: "provider2",
      policy: policy2,
      internal_class: @good_provider_class
    )

    verifier = Gem::Attestation::Verifier.new(providers: [provider1, provider2])
    result = verifier.verify_checksums(["SHA256:abc123"])

    assert result.passed?
    assert_equal 2, result.provider_results.size
  end

  def test_result_summary
    policy = Gem::Attestation::Policy.new(name: "test", policy_type: "not_bad")
    provider = Gem::Attestation::Provider.new(
      name: "test",
      policy: policy,
      internal_class: @good_provider_class
    )

    verifier = Gem::Attestation::Verifier.new(providers: [provider])
    result = verifier.verify_checksums(["SHA256:abc123"])

    summary = result.summary

    assert_match(/attestation verification/i, summary)
    assert_match(/test/, summary)
    assert_match(/good/i, summary)
  end

  def test_result_failure_message
    policy = Gem::Attestation::Policy.new(name: "test", policy_type: "not_bad")
    provider = Gem::Attestation::Provider.new(
      name: "test",
      policy: policy,
      internal_class: @bad_provider_class
    )

    verifier = Gem::Attestation::Verifier.new(providers: [provider])
    result = verifier.verify_checksums(["SHA256:abc123"])

    message = result.failure_message

    assert_match(/failed/i, message)
    assert_match(/test/, message)
  end

  def test_from_config
    config = {
      enabled: true,
      providers: [
        { name: "cooldown", policy: "not_bad", internal: true }
      ]
    }

    verifier = Gem::Attestation::Verifier.from_config(config)

    assert_equal 1, verifier.providers.size
    assert_equal "cooldown", verifier.providers.first.name
  end

  def test_from_config_with_nil_returns_empty_verifier
    verifier = Gem::Attestation::Verifier.from_config(nil)

    assert_equal 0, verifier.providers.size
  end
end
