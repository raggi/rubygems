# frozen_string_literal: true

require "json"
require "net/http"
require "time"

##
# RubyGems attestation provider implementing the "dependency cooldown" strategy
#
# This provider checks if a gem was published recently and returns:
# - "unknown" for gems published < 24 hours ago
# - "good" for gems published >= 24 hours ago
#
# The goal is to give the community time to identify and report malicious packages
# before they are widely adopted.

module RubygemsAttestationCooldown
  VERSION = "1.0.0"
  COOLDOWN_HOURS = 24
  RUBYGEMS_API = "https://rubygems.org/api/v1"

  ##
  # CLI interface for the attestation provider

  class CLI
    def self.run
      new.run
    end

    def run
      # Read checksums from stdin (one per line)
      checksums = []
      $stdin.each_line do |line|
        line.strip!
        next if line.empty?
        checksums << line
      end

      # Process each checksum and output JSON verdict
      checksums.each do |checksum|
        verdict = verify_checksum(checksum)
        puts verdict.to_json
      end
    end

    private

    def verify_checksum(checksum)
      # Note: Since we can't directly query by checksum, we return unknown
      # In a production implementation, you would need to:
      # 1. Maintain a database mapping checksums to gem names/versions
      # 2. Or receive additional metadata with the checksum
      # 3. Or integrate with RubyGems.org's attestation API

      {
        checksum: checksum,
        verdict: "unknown",
        notes: "Cooldown provider cannot verify by checksum alone (requires gem metadata)",
      }
    rescue => e
      {
        checksum: checksum,
        verdict: "unknown",
        notes: "Error during verification: #{e.message}",
      }
    end

    ##
    # Checks if a specific gem version is within the cooldown period
    # This method would be used if gem name/version were provided

    def check_gem_version(gem_name, gem_version, checksum)
      uri = URI("#{RUBYGEMS_API}/versions/#{gem_name}-#{gem_version}.json")

      response = fetch_with_timeout(uri, timeout: 10)

      unless response.is_a?(Net::HTTPSuccess)
        return {
          checksum: checksum,
          verdict: "unknown",
          notes: "Could not fetch gem metadata from RubyGems.org (HTTP #{response.code})",
        }
      end

      data = JSON.parse(response.body)
      created_at = Time.parse(data["created_at"])
      age_hours = (Time.now - created_at) / 3600

      if age_hours < COOLDOWN_HOURS
        {
          checksum: checksum,
          verdict: "unknown",
          notes: "Gem published #{age_hours.round(1)}h ago (cooldown: #{COOLDOWN_HOURS}h)",
        }
      else
        {
          checksum: checksum,
          verdict: "good",
          notes: "Cooldown period satisfied (#{age_hours.round(1)}h old)",
        }
      end
    rescue JSON::ParserError, ArgumentError => e
      {
        checksum: checksum,
        verdict: "unknown",
        notes: "Failed to parse gem metadata: #{e.message}",
      }
    rescue SocketError, Timeout::Error, Errno::ECONNREFUSED, Net::OpenTimeout, Net::ReadTimeout => e
      {
        checksum: checksum,
        verdict: "unknown",
        notes: "Network error checking cooldown: #{e.class.name}",
      }
    end

    def fetch_with_timeout(uri, timeout:)
      Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                      open_timeout: timeout, read_timeout: timeout) do |http|
        request = Net::HTTP::Get.new(uri)
        request["User-Agent"] = "rubygems-attestation-cooldown/#{VERSION}"
        http.request(request)
      end
    end
  end
end
