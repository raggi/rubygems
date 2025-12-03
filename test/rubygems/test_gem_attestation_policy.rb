# frozen_string_literal: true

require_relative "helper"
require "rubygems/attestation"

class TestGemAttestationPolicy < Gem::TestCase
  def test_initialize_with_valid_policy
    policy = Gem::Attestation::Policy.new(
      name: "test_provider",
      policy_type: "not_bad"
    )

    assert_equal "test_provider", policy.name
    assert_equal "not_bad", policy.policy_type
  end

  def test_initialize_with_invalid_policy_raises_error
    assert_raises ArgumentError do
      Gem::Attestation::Policy.new(
        name: "test",
        policy_type: "invalid"
      )
    end
  end

  def test_not_bad_policy_allows_good_verdict
    policy = Gem::Attestation::Policy.new(name: "test", policy_type: "not_bad")
    verdict = Gem::Attestation::Verdict.new(checksum: "SHA256:abc", verdict: :good)

    assert policy.evaluate(verdict)
  end

  def test_not_bad_policy_allows_unknown_verdict
    policy = Gem::Attestation::Policy.new(name: "test", policy_type: "not_bad")
    verdict = Gem::Attestation::Verdict.new(checksum: "SHA256:abc", verdict: :unknown)

    assert policy.evaluate(verdict)
  end

  def test_not_bad_policy_blocks_bad_verdict
    policy = Gem::Attestation::Policy.new(name: "test", policy_type: "not_bad")
    verdict = Gem::Attestation::Verdict.new(checksum: "SHA256:abc", verdict: :bad)

    refute policy.evaluate(verdict)
  end

  def test_require_good_policy_allows_good_verdict
    policy = Gem::Attestation::Policy.new(name: "test", policy_type: "require_good")
    verdict = Gem::Attestation::Verdict.new(checksum: "SHA256:abc", verdict: :good)

    assert policy.evaluate(verdict)
  end

  def test_require_good_policy_blocks_unknown_verdict
    policy = Gem::Attestation::Policy.new(name: "test", policy_type: "require_good")
    verdict = Gem::Attestation::Verdict.new(checksum: "SHA256:abc", verdict: :unknown)

    refute policy.evaluate(verdict)
  end

  def test_require_good_policy_blocks_bad_verdict
    policy = Gem::Attestation::Policy.new(name: "test", policy_type: "require_good")
    verdict = Gem::Attestation::Verdict.new(checksum: "SHA256:abc", verdict: :bad)

    refute policy.evaluate(verdict)
  end

  def test_failure_message_for_not_bad_policy
    policy = Gem::Attestation::Policy.new(name: "test", policy_type: "not_bad")
    verdict = Gem::Attestation::Verdict.new(checksum: "SHA256:abc", verdict: :bad)

    message = policy.failure_message(verdict)

    assert_match(/not_bad/i, message)
  end

  def test_failure_message_for_require_good_policy_with_unknown
    policy = Gem::Attestation::Policy.new(name: "test", policy_type: "require_good")
    verdict = Gem::Attestation::Verdict.new(checksum: "SHA256:abc", verdict: :unknown)

    message = policy.failure_message(verdict)

    assert_match(/unknown/i, message)
    assert_match(/good/i, message)
  end

  def test_description
    policy = Gem::Attestation::Policy.new(name: "test", policy_type: "not_bad")

    assert_match(/good/i, policy.description)
    assert_match(/unknown/i, policy.description)
  end
end
