# frozen_string_literal: true

require_relative "../command"
require_relative "../attestation"

##
# Manages attestation providers and configuration

class Gem::Commands::AttestationCommand < Gem::Command
  def initialize
    super "attestation", "Manage attestation providers and configuration",
          action: nil

    add_option("-l", "--list", "List available attestation providers") do |_value, options|
      options[:action] = :list
    end

    add_option("-v", "--verify FILE", "Verify a gem file's attestations") do |value, options|
      options[:action] = :verify
      options[:gem_file] = value
    end

    add_option("-s", "--show-config", "Show current attestation configuration") do |_value, options|
      options[:action] = :show_config
    end

    add_option("-e", "--enable", "Enable attestation verification") do |_value, options|
      options[:action] = :enable
    end

    add_option("-d", "--disable", "Disable attestation verification") do |_value, options|
      options[:action] = :disable
    end
  end

  def arguments # :nodoc:
    "No arguments for list/show-config\n" \
    "FILE for verify"
  end

  def usage # :nodoc:
    "#{program_name} [options]"
  end

  def description # :nodoc:
    <<-EOF
The attestation command manages attestation providers and configuration.

Available subcommands:
  --list          List all available attestation providers (internal and external)
  --verify FILE   Verify attestations for a specific gem file
  --show-config   Display current attestation configuration
  --enable        Enable attestation verification
  --disable       Disable attestation verification

Examples:
  gem attestation --list
  gem attestation --verify path/to/gem-1.0.0.gem
  gem attestation --show-config
  gem attestation --enable
    EOF
  end

  def execute
    action = options[:action] || :list

    case action
    when :list
      list_providers
    when :verify
      verify_gem
    when :show_config
      show_config
    when :enable
      enable_attestation
    when :disable
      disable_attestation
    else
      raise Gem::CommandLineError, "Unknown action: #{action}"
    end
  end

  private

  def list_providers
    providers = Gem::Attestation.list_providers

    if providers.empty?
      say "No attestation providers found."
      say ""
      say "To install an external provider, install a gem that provides a binary"
      say "named 'rubygems-attestation-{name}' (e.g., rubygems-attestation-sigstore)"
      return
    end

    say "Available attestation providers:"
    say ""

    providers.each do |provider|
      status = provider[:available] ? "✓" : "✗"
      say "  #{status} #{provider[:name]} (#{provider[:type]})"
      say "      #{provider[:description]}"
      say "      Binary: #{provider[:binary]}" if provider[:binary]
      say ""
    end

    say "To configure providers, edit ~/.gemrc:"
    say ""
    say "  attestation:"
    say "    enabled: true"
    say "    providers:"
    say "      - name: cooldown"
    say "        internal: true"
    say "        policy: not_bad"
    say ""
  end

  def verify_gem
    gem_file = options[:gem_file]

    unless gem_file
      raise Gem::CommandLineError, "No gem file specified. Use --verify FILE"
    end

    unless File.exist?(gem_file)
      raise Gem::CommandLineError, "Gem file not found: #{gem_file}"
    end

    config = Gem.configuration.attestation

    unless config && (config[:enabled] || config["enabled"])
      alert_warning "Attestation verification is not enabled in configuration"
      say "You can enable it with: gem attestation --enable"
      say "Or configure it in ~/.gemrc"
      terminate_interaction 1
    end

    say "Verifying attestations for #{gem_file}..."
    say ""

    begin
      package = Gem::Package.new(gem_file)
      result = Gem::Attestation.verify_package(package, config)

      if result
        say result.summary
        say ""
        say "✓ All attestation checks passed"
      else
        say "No attestation providers configured or attestation disabled"
      end
    rescue Gem::Attestation::VerificationError => e
      alert_error "Attestation verification failed:"
      say ""
      say e.message
      terminate_interaction 1
    rescue => e
      alert_error "Error during verification: #{e.message}"
      say e.backtrace.join("\n") if Gem.configuration.backtrace
      terminate_interaction 1
    end
  end

  def show_config
    config = Gem.configuration.attestation

    say "Current attestation configuration:"
    say ""

    if config.nil? || config.empty?
      say "  No configuration found (using defaults)"
      say ""
      say "  Default configuration:"
      say "    enabled: false"
      say "    providers: []"
    else
      say "  Enabled: #{config[:enabled] || config['enabled']}"
      say ""

      providers = config[:providers] || config["providers"] || []
      if providers.empty?
        say "  No providers configured"
      else
        say "  Providers:"
        providers.each do |provider|
          name = provider[:name] || provider["name"]
          policy = provider[:policy] || provider["policy"]
          internal = provider[:internal] || provider["internal"]
          binary = provider[:binary] || provider["binary"]

          say "    - #{name}"
          say "        Policy: #{policy}"
          say "        Internal: #{internal}" if internal
          say "        Binary: #{binary}" if binary
        end
      end
    end

    say ""
    say "Configuration file: #{Gem::ConfigFile::SYSTEM_WIDE_CONFIG_FILE}"
    say "                    ~/.gemrc"
  end

  def enable_attestation
    say "Enabling attestation verification..."
    say ""
    say "To enable attestation, add the following to your ~/.gemrc:"
    say ""
    say "  attestation:"
    say "    enabled: true"
    say "    providers:"
    say "      - name: cooldown"
    say "        internal: true"
    say "        policy: not_bad"
    say ""
    say "You can also enable it temporarily with:"
    say "  gem install GEMNAME --attestation"
    say ""
    say "Note: This command shows instructions only. Automatic modification"
    say "of ~/.gemrc is not yet implemented."
  end

  def disable_attestation
    say "Disabling attestation verification..."
    say ""
    say "To disable attestation, edit your ~/.gemrc and set:"
    say ""
    say "  attestation:"
    say "    enabled: false"
    say ""
    say "Or remove the attestation configuration entirely."
    say ""
    say "You can also disable it temporarily with:"
    say "  gem install GEMNAME --no-attestation"
    say ""
    say "Note: This command shows instructions only. Automatic modification"
    say "of ~/.gemrc is not yet implemented."
  end
end
