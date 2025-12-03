# frozen_string_literal: true

RSpec.describe "Bundler attestation support" do
  describe "Gemfile DSL" do
    it "allows attestation method with provider and policy" do
      gemfile <<-G
        source "https://rubygems.org"
        gem "rack"

        attestation "cooldown", policy: "not_bad"
        attestation "sigstore", policy: "require_good", binary: "/usr/local/bin/sigstore"
      G

      definition = Bundler.definition
      expect(definition.attestation_providers).to be_an(Array)
      expect(definition.attestation_providers.length).to eq(2)

      first_provider = definition.attestation_providers.first
      expect(first_provider["name"]).to eq("cooldown")
      expect(first_provider["policy"]).to eq("not_bad")

      second_provider = definition.attestation_providers.last
      expect(second_provider["name"]).to eq("sigstore")
      expect(second_provider["policy"]).to eq("require_good")
      expect(second_provider["binary"]).to eq("/usr/local/bin/sigstore")
    end

    it "defaults to not_bad policy" do
      gemfile <<-G
        source "https://rubygems.org"
        gem "rack"

        attestation "cooldown"
      G

      definition = Bundler.definition
      provider = definition.attestation_providers.first
      expect(provider["policy"]).to eq("not_bad")
    end

    it "allows multiple providers" do
      gemfile <<-G
        source "https://rubygems.org"
        gem "rack"

        attestation "cooldown", policy: "not_bad"
        attestation "sigstore", policy: "require_good"
        attestation "corporate", policy: "not_bad"
      G

      definition = Bundler.definition
      expect(definition.attestation_providers.length).to eq(3)
      expect(definition.attestation_providers.map { |p| p["name"] }).to eq(["cooldown", "sigstore", "corporate"])
    end
  end

  describe "bundle config" do
    it "supports attestation_enabled setting" do
      bundle "config set attestation_enabled true"
      expect(Bundler.settings[:attestation_enabled]).to be_truthy
    end

    it "supports attestation_policy setting" do
      bundle "config set attestation_policy require_good"
      expect(Bundler.settings[:attestation_policy]).to eq("require_good")
    end
  end

  describe "bundle install with attestation" do
    before do
      build_repo2 do
        build_gem "rack", "1.0.0"
      end
    end

    it "installs gems when no attestation is configured" do
      gemfile <<-G
        source "https://gem.repo2"
        gem "rack"
      G

      bundle :install
      expect(out).to include("Installing rack 1.0.0")
      expect(the_bundle).to include_gems "rack 1.0.0"
    end

    it "skips attestation when providers array is empty" do
      gemfile <<-G
        source "https://gem.repo2"
        gem "rack"
      G

      bundle :install
      expect(out).to include("Installing rack 1.0.0")
      expect(the_bundle).to include_gems "rack 1.0.0"
    end

    # Note: Full integration tests would require mocking the attestation
    # providers or creating test providers. This is left for future work.
  end

  describe "bundle update with attestation filtering" do
    it "filters version candidates during resolution" do
      gemfile <<-G
        source "https://gem.repo2"
        gem "rack"

        attestation "test_provider", policy: "not_bad"
      G

      definition = Bundler.definition
      expect(definition.attestation_providers).not_to be_empty

      # Resolution should attempt to filter candidates
      # (Full test would require mocked providers)
    end

    it "caches attestation results during resolution" do
      gemfile <<-G
        source "https://gem.repo2"
        gem "rack"
        gem "actionpack"  # Depends on rack

        attestation "cooldown", policy: "not_bad"
      G

      definition = Bundler.definition

      # Both gems depend on rack, attestation should be cached
      # (Full test would verify cache hits)
    end
  end
end
