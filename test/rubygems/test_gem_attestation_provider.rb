# frozen_string_literal: true

require_relative "helper"
require "rubygems/attestation"

class TestGemAttestationProvider < Gem::TestCase
  def setup
    super
    @policy = Gem::Attestation::Policy.new(name: "test", policy_type: "not_bad")
  end

  def test_initialize
    provider = Gem::Attestation::Provider.new(
      name: "test",
      policy: @policy
    )

    assert_equal "test", provider.name
    assert_equal @policy, provider.policy
    refute provider.internal?
  end

  def test_initialize_with_internal_class
    internal_class = Class.new do
      def self.verify(checksums)
        checksums.map do |checksum|
          Gem::Attestation::Verdict.new(checksum: checksum, verdict: :good)
        end
      end
    end

    provider = Gem::Attestation::Provider.new(
      name: "test",
      policy: @policy,
      internal_class: internal_class
    )

    assert provider.internal?
  end

  def test_verify_with_internal_provider
    internal_class = Class.new do
      def self.verify(checksums)
        checksums.map do |checksum|
          Gem::Attestation::Verdict.new(
            checksum: checksum,
            verdict: :good,
            notes: "Internal test"
          )
        end
      end
    end

    provider = Gem::Attestation::Provider.new(
      name: "test",
      policy: @policy,
      internal_class: internal_class
    )

    verdicts = provider.verify(["SHA256:abc123"])

    assert_equal 1, verdicts.size
    assert_equal "SHA256:abc123", verdicts.first.checksum
    assert_equal :good, verdicts.first.verdict
    assert_equal "Internal test", verdicts.first.notes
  end

  def test_verify_with_empty_checksums
    provider = Gem::Attestation::Provider.new(
      name: "test",
      policy: @policy
    )

    verdicts = provider.verify([])

    assert_equal 0, verdicts.size
  end

  def test_verify_handles_internal_provider_errors
    internal_class = Class.new do
      def self.verify(_checksums)
        raise "Internal error"
      end
    end

    provider = Gem::Attestation::Provider.new(
      name: "test",
      policy: @policy,
      internal_class: internal_class
    )

    verdicts = provider.verify(["SHA256:abc123"])

    assert_equal 1, verdicts.size
    assert_equal :unknown, verdicts.first.verdict
    assert_match(/error/i, verdicts.first.notes)
  end

  def test_available_returns_true_for_internal_provider
    internal_class = Class.new

    provider = Gem::Attestation::Provider.new(
      name: "test",
      policy: @policy,
      internal_class: internal_class
    )

    assert provider.available?
  end

  def test_find_binary_returns_nil_when_not_found
    provider = Gem::Attestation::Provider.new(
      name: "nonexistent",
      policy: @policy
    )

    assert_nil provider.find_binary
  end
end
