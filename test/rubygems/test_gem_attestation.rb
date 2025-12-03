# frozen_string_literal: true

require_relative "helper"
require "rubygems/attestation"
require "rubygems/package"

class TestGemAttestation < Gem::TestCase
  def setup
    super

    @gem_file = File.join(@tempdir, "test-1.0.0.gem")

    # Create a test gem
    spec = quick_gem "test", "1.0.0"
    util_build_gem spec

    FileUtils.mv(File.join(@tempdir, "test-1.0.0.gem"), @gem_file)
  end

  def test_verify_package_with_disabled_config
    config = { enabled: false, providers: [] }
    package = Gem::Package.new(@gem_file)

    result = Gem::Attestation.verify_package(package, config)

    assert_nil result
  end

  def test_verify_package_with_no_providers
    config = { enabled: true, providers: [] }
    package = Gem::Package.new(@gem_file)

    result = Gem::Attestation.verify_package(package, config)

    assert result.passed?
  end

  def test_verify_package_with_passing_provider
    good_provider_class = Class.new do
      def self.verify(checksums)
        checksums.map do |checksum|
          Gem::Attestation::Verdict.new(
            checksum: checksum,
            verdict: :good,
            notes: "Test passed"
          )
        end
      end
    end

    config = {
      enabled: true,
      providers: [
        { name: "test", policy: "not_bad", internal: true }
      ]
    }

    # Inject our test provider
    Gem::Attestation::Verifier.stub :resolve_internal_provider, good_provider_class do
      package = Gem::Package.new(@gem_file)
      result = Gem::Attestation.verify_package(package, config)

      assert result.passed?
    end
  end

  def test_verify_package_with_failing_provider_raises_error
    bad_provider_class = Class.new do
      def self.verify(checksums)
        checksums.map do |checksum|
          Gem::Attestation::Verdict.new(
            checksum: checksum,
            verdict: :bad,
            notes: "Test failed"
          )
        end
      end
    end

    config = {
      enabled: true,
      providers: [
        { name: "test", policy: "not_bad", internal: true }
      ]
    }

    # Inject our test provider
    Gem::Attestation::Verifier.stub :resolve_internal_provider, bad_provider_class do
      package = Gem::Package.new(@gem_file)

      assert_raises Gem::Attestation::VerificationError do
        Gem::Attestation.verify_package(package, config)
      end
    end
  end

  def test_verify_checksums
    checksums = ["SHA256:abc123", "SHA256:def456"]

    good_provider_class = Class.new do
      def self.verify(checksums)
        checksums.map do |checksum|
          Gem::Attestation::Verdict.new(
            checksum: checksum,
            verdict: :good,
            notes: "Test passed"
          )
        end
      end
    end

    config = {
      enabled: true,
      providers: [
        { name: "test", policy: "not_bad", internal: true }
      ]
    }

    Gem::Attestation::Verifier.stub :resolve_internal_provider, good_provider_class do
      result = Gem::Attestation.verify_checksums(checksums, config)

      assert result.passed?
    end
  end

  def test_list_providers_includes_cooldown
    providers = Gem::Attestation.list_providers

    cooldown = providers.find { |p| p[:name] == "cooldown" }

    assert cooldown
    assert_equal "internal", cooldown[:type]
    assert cooldown[:available]
  end

  def test_package_attestation_checksum
    package = Gem::Package.new(@gem_file)
    checksum = package.attestation_checksum

    assert_match(/^SHA256:[0-9a-f]{64}$/, checksum)
  end

  def test_package_attestation_checksum_is_cached
    package = Gem::Package.new(@gem_file)
    checksum1 = package.attestation_checksum
    checksum2 = package.attestation_checksum

    assert_equal checksum1, checksum2
  end
end
