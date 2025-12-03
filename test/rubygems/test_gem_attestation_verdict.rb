# frozen_string_literal: true

require_relative "helper"
require "rubygems/attestation"

class TestGemAttestationVerdict < Gem::TestCase
  def test_initialize_with_valid_verdict
    verdict = Gem::Attestation::Verdict.new(
      checksum: "SHA256:abc123",
      verdict: :good,
      notes: "All checks passed"
    )

    assert_equal "SHA256:abc123", verdict.checksum
    assert_equal :good, verdict.verdict
    assert_equal "All checks passed", verdict.notes
  end

  def test_initialize_normalizes_verdict_string
    verdict = Gem::Attestation::Verdict.new(
      checksum: "SHA256:abc123",
      verdict: "GOOD"
    )

    assert_equal :good, verdict.verdict
  end

  def test_initialize_with_invalid_verdict_raises_error
    assert_raises ArgumentError do
      Gem::Attestation::Verdict.new(
        checksum: "SHA256:abc123",
        verdict: :invalid
      )
    end
  end

  def test_initialize_with_nil_checksum_raises_error
    assert_raises ArgumentError do
      Gem::Attestation::Verdict.new(
        checksum: nil,
        verdict: :good
      )
    end
  end

  def test_from_json
    json = {
      "checksum" => "SHA256:abc123",
      "verdict" => "unknown",
      "notes" => "No data available"
    }

    verdict = Gem::Attestation::Verdict.from_json(json)

    assert_equal "SHA256:abc123", verdict.checksum
    assert_equal :unknown, verdict.verdict
    assert_equal "No data available", verdict.notes
  end

  def test_good_predicate
    verdict = Gem::Attestation::Verdict.new(checksum: "SHA256:abc", verdict: :good)
    assert verdict.good?
    refute verdict.unknown?
    refute verdict.bad?
  end

  def test_unknown_predicate
    verdict = Gem::Attestation::Verdict.new(checksum: "SHA256:abc", verdict: :unknown)
    refute verdict.good?
    assert verdict.unknown?
    refute verdict.bad?
  end

  def test_bad_predicate
    verdict = Gem::Attestation::Verdict.new(checksum: "SHA256:abc", verdict: :bad)
    refute verdict.good?
    refute verdict.unknown?
    assert verdict.bad?
  end

  def test_to_h
    verdict = Gem::Attestation::Verdict.new(
      checksum: "SHA256:abc123",
      verdict: :good,
      notes: "Test notes"
    )

    hash = verdict.to_h

    assert_equal "SHA256:abc123", hash[:checksum]
    assert_equal "good", hash[:verdict]
    assert_equal "Test notes", hash[:notes]
  end

  def test_to_s
    verdict = Gem::Attestation::Verdict.new(
      checksum: "SHA256:abc123",
      verdict: :good,
      notes: "Test notes"
    )

    assert_equal "SHA256:abc123: good (Test notes)", verdict.to_s
  end
end
