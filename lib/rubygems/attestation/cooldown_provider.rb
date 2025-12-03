# frozen_string_literal: true

require "net/http"
require "json"
require "time"

class Gem::Attestation
  ##
  # Internal "dependency cooldown" attestation provider
  #
  # This provider implements a simple security strategy:
  # - Returns "unknown" for gems published less than 24 hours ago
  # - Returns "good" for gems published 24+ hours ago
  #
  # This helps protect against supply-chain attacks on newly published gems
  # by giving the community time to identify and report malicious packages.

  class CooldownProvider
    COOLDOWN_HOURS = 24
    RUBYGEMS_API = "https://rubygems.org/api/v1/versions"

    ##
    # Verifies checksums by checking gem publish dates
    #
    # @param checksums [Array<String>] List of checksums (format: "SHA256:hex")
    # @return [Array<Verdict>] List of verdicts

    def self.verify(checksums)
      checksums.map do |checksum|
        verify_single(checksum)
      end
    end

    ##
    # Verifies a single checksum
    #
    # Note: Since checksums don't directly map to gem names/versions,
    # we return "unknown" as we can't query RubyGems.org by checksum alone.
    # A more complete implementation would require additional metadata.

    def self.verify_single(checksum)
      # For now, return unknown with a note about the cooldown strategy
      # In a real implementation, this would need access to gem metadata
      # (name/version) to query the RubyGems.org API

      Verdict.new(
        checksum: checksum,
        verdict: :unknown,
        notes: "Cooldown provider requires gem metadata (not yet implemented)"
      )
    rescue => e
      Verdict.new(
        checksum: checksum,
        verdict: :unknown,
        notes: "Cooldown check failed: #{e.message}"
      )
    end

    ##
    # Checks if a gem version is within the cooldown period
    #
    # @param gem_name [String] Name of the gem
    # @param gem_version [String] Version of the gem
    # @return [Verdict]

    def self.check_gem_version(gem_name, gem_version, checksum)
      uri = URI("#{RUBYGEMS_API}/#{gem_name}-#{gem_version}.json")

      response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 10, read_timeout: 10) do |http|
        request = Net::HTTP::Get.new(uri)
        http.request(request)
      end

      unless response.is_a?(Net::HTTPSuccess)
        return Verdict.new(
          checksum: checksum,
          verdict: :unknown,
          notes: "Could not fetch gem metadata from RubyGems.org (status: #{response.code})"
        )
      end

      data = JSON.parse(response.body)
      created_at = Time.parse(data["created_at"])
      age_hours = (Time.now - created_at) / 3600

      if age_hours < COOLDOWN_HOURS
        Verdict.new(
          checksum: checksum,
          verdict: :unknown,
          notes: "Gem published #{age_hours.round(1)}h ago (cooldown: #{COOLDOWN_HOURS}h)"
        )
      else
        Verdict.new(
          checksum: checksum,
          verdict: :good,
          notes: "Cooldown period satisfied (#{age_hours.round(1)}h old)"
        )
      end
    rescue JSON::ParserError, ArgumentError => e
      Verdict.new(
        checksum: checksum,
        verdict: :unknown,
        notes: "Failed to parse gem metadata: #{e.message}"
      )
    rescue SocketError, Timeout::Error, Errno::ECONNREFUSED, Net::OpenTimeout, Net::ReadTimeout => e
      Verdict.new(
        checksum: checksum,
        verdict: :unknown,
        notes: "Network error checking cooldown: #{e.class}"
      )
    end
  end
end
