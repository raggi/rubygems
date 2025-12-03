# frozen_string_literal: true

require_relative "helper"
require "rubygems/installer"

class TestGemInstallerAttestation < Gem::InstallerTestCase
  def setup
    super

    @spec = quick_gem "a" do |spec|
      spec.files = %w[lib/a.rb]
    end

    util_build_gem @spec

    @gem = @spec.cache_file

    @installer = Gem::Installer.at @gem
  end

  def test_install_with_attestation_disabled
    # Save original config
    original_config = Gem.configuration.attestation

    begin
      # Disable attestation
      Gem.configuration.attestation = { enabled: false }

      # Should install successfully without attestation checks
      @installer.install

      assert_path_exist File.join(@gemhome, "gems", @spec.full_name)
    ensure
      Gem.configuration.attestation = original_config
    end
  end

  def test_install_with_attestation_enabled_and_passing_provider
    original_config = Gem.configuration.attestation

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

    begin
      Gem.configuration.attestation = {
        enabled: true,
        providers: [
          { name: "test", policy: "not_bad", internal: true }
        ]
      }

      Gem::Attestation::Verifier.stub :resolve_internal_provider, good_provider_class do
        @installer.install

        assert_path_exist File.join(@gemhome, "gems", @spec.full_name)
      end
    ensure
      Gem.configuration.attestation = original_config
    end
  end

  def test_install_with_attestation_enabled_and_failing_provider
    original_config = Gem.configuration.attestation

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

    begin
      Gem.configuration.attestation = {
        enabled: true,
        providers: [
          { name: "test", policy: "not_bad", internal: true }
        ]
      }

      Gem::Attestation::Verifier.stub :resolve_internal_provider, bad_provider_class do
        e = assert_raises Gem::InstallError do
          @installer.install
        end

        assert_match(/attestation verification failed/i, e.message)
        refute_path_exist File.join(@gemhome, "gems", @spec.full_name)
      end
    ensure
      Gem.configuration.attestation = original_config
    end
  end

  def test_install_with_force_flag_skips_attestation
    original_config = Gem.configuration.attestation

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

    begin
      Gem.configuration.attestation = {
        enabled: true,
        providers: [
          { name: "test", policy: "not_bad", internal: true }
        ]
      }

      @installer.options[:force] = true

      Gem::Attestation::Verifier.stub :resolve_internal_provider, bad_provider_class do
        # Should succeed despite bad attestation because force is enabled
        @installer.install

        assert_path_exist File.join(@gemhome, "gems", @spec.full_name)
      end
    ensure
      Gem.configuration.attestation = original_config
    end
  end

  def test_install_with_command_line_attestation_override
    original_config = Gem.configuration.attestation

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

    begin
      # Config has it disabled
      Gem.configuration.attestation = { enabled: false }

      # But command-line enables it
      @installer.options[:attestation_enabled] = true
      @installer.options[:attestation_policies] = { "test" => "not_bad" }

      Gem::Attestation::Verifier.stub :resolve_internal_provider, good_provider_class do
        @installer.install

        assert_path_exist File.join(@gemhome, "gems", @spec.full_name)
      end
    ensure
      Gem.configuration.attestation = original_config
    end
  end
end
