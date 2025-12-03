# frozen_string_literal: true

Gem::Specification.new do |spec|
  spec.name = "rubygems-attestation-cooldown"
  spec.version = "1.0.0"
  spec.authors = ["RubyGems Team"]
  spec.email = ["rubygems-developers@rubyforge.org"]

  spec.summary = "Dependency cooldown attestation provider for RubyGems"
  spec.description = <<-DESC
    A reference implementation of a RubyGems attestation provider that implements
    the "dependency cooldown" strategy. This provider returns "unknown" for gems
    published less than 24 hours ago, helping protect against supply-chain attacks
    by giving the community time to identify and report malicious packages.
  DESC
  spec.homepage = "https://github.com/rubygems/rubygems"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 2.7.0"

  spec.metadata = {
    "bug_tracker_uri" => "https://github.com/rubygems/rubygems/issues",
    "changelog_uri" => "https://github.com/rubygems/rubygems/blob/master/CHANGELOG.md",
    "source_code_uri" => "https://github.com/rubygems/rubygems",
  }

  spec.files = Dir["lib/**/*", "exe/*", "README.md", "LICENSE.txt"]
  spec.bindir = "exe"
  spec.executables = ["rubygems-attestation-cooldown"]
  spec.require_paths = ["lib"]
end
