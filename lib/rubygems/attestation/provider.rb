# frozen_string_literal: true

require "json"
require "open3"

class Gem::Attestation
  ##
  # Represents an attestation provider that can verify gem checksums
  #
  # Providers can be:
  # - External binaries (invoked via command line)
  # - Internal Ruby classes (for bundled providers)

  class Provider
    DEFAULT_TIMEOUT = 30

    attr_reader :name, :policy, :binary_path, :internal_class

    ##
    # Creates a new Provider instance
    #
    # @param name [String] Provider name (e.g., "sigstore", "cooldown")
    # @param policy [Policy] The policy to apply to this provider's verdicts
    # @param binary_path [String, nil] Optional custom path to provider binary
    # @param internal_class [Class, nil] Optional Ruby class for internal providers
    # @param timeout [Integer] Timeout in seconds for provider execution

    def initialize(name:, policy:, binary_path: nil, internal_class: nil, timeout: DEFAULT_TIMEOUT)
      @name = name
      @policy = policy
      @binary_path = binary_path
      @internal_class = internal_class
      @timeout = timeout
    end

    ##
    # Verifies a list of checksums using this provider
    #
    # @param checksums [Array<String>] List of checksums to verify
    # @return [Array<Verdict>] List of verdicts, one per checksum

    def verify(checksums)
      return [] if checksums.empty?

      if internal?
        verify_internal(checksums)
      else
        verify_external(checksums)
      end
    rescue => e
      # If provider fails, return unknown verdicts with error message
      checksums.map do |checksum|
        Verdict.new(
          checksum: checksum,
          verdict: :unknown,
          notes: "Provider error: #{e.message}"
        )
      end
    end

    ##
    # @return [Boolean] True if this is an internal (Ruby) provider

    def internal?
      !@internal_class.nil?
    end

    ##
    # @return [Boolean] True if this provider is available

    def available?
      if internal?
        true
      else
        !find_binary.nil?
      end
    end

    ##
    # Finds the provider binary in PATH or uses custom path
    #
    # @return [String, nil] Path to binary or nil if not found

    def find_binary
      return @binary_path if @binary_path && File.executable?(@binary_path)

      binary_name = "rubygems-attestation-#{@name}"

      # Search in PATH
      ENV["PATH"].split(File::PATH_SEPARATOR).each do |dir|
        path = File.join(dir, binary_name)
        return path if File.executable?(path)
      end

      nil
    end

    def to_s
      "Provider[#{@name}]"
    end

    def inspect
      "#<#{self.class} name=#{@name.inspect} policy=#{@policy.inspect} internal=#{internal?}>"
    end

    private

    def verify_internal(checksums)
      unless @internal_class.respond_to?(:verify)
        raise "Internal provider class #{@internal_class} does not respond to :verify"
      end

      @internal_class.verify(checksums)
    end

    def verify_external(checksums)
      binary = find_binary
      unless binary
        raise "Provider binary not found: rubygems-attestation-#{@name}"
      end

      # Prepare input: one checksum per line
      input = checksums.join("\n") + "\n"

      # Execute provider with protocol v1
      stdout, stderr, status = Open3.capture3(
        binary, "--stdin", "v1",
        stdin_data: input,
        timeout: @timeout
      )

      unless status.success?
        raise "Provider exited with status #{status.exitstatus}: #{stderr}"
      end

      # Parse output: one JSON object per line
      parse_provider_output(stdout, checksums)
    rescue Timeout::Error
      raise "Provider timed out after #{@timeout} seconds"
    end

    def parse_provider_output(stdout, checksums)
      verdicts = []

      stdout.each_line do |line|
        line.strip!
        next if line.empty?

        begin
          json = JSON.parse(line)
          verdicts << Verdict.from_json(json)
        rescue JSON::ParserError => e
          # Skip malformed lines, log warning
          warn "Warning: Failed to parse provider output: #{e.message}"
        end
      end

      # Verify we got a verdict for each checksum
      missing = checksums - verdicts.map(&:checksum)
      missing.each do |checksum|
        verdicts << Verdict.new(
          checksum: checksum,
          verdict: :unknown,
          notes: "Provider did not return verdict for this checksum"
        )
      end

      verdicts
    end
  end
end
