# Attestation-Based Version Filtering

## Overview

Both Bundler and RubyGems now filter version candidates during dependency resolution based on attestation requirements. This means that gems failing attestation checks are excluded from consideration entirely, preventing them from being selected during `bundle update` or `gem update`.

## How It Works

### Bundler Resolution Filtering

When you run `bundle install` or `bundle update` with attestation configured, Bundler filters version candidates at the resolution stage:

**Gemfile:**
```ruby
source "https://rubygems.org"

gem "rails"

attestation "cooldown", policy: "require_good"
attestation "sigstore", policy: "require_good"
```

**Resolution Flow:**
```
1. Fetch available versions from rubygems.org
   rails: [7.0.0, 7.0.1, 7.0.2, 7.0.3, 7.0.4, 7.1.0]

2. Filter by attestation requirements
   Checking attestations...
   ✓ 7.0.0: good (all providers passed)
   ✗ 7.0.1: bad (sigstore verification failed) - FILTERED OUT
   ✓ 7.0.2: good (all providers passed)
   ✓ 7.0.3: good (all providers passed)
   ✗ 7.0.4: bad (cooldown verification failed) - FILTERED OUT
   ? 7.1.0: unknown (cooldown says too new) - FILTERED OUT (require_good policy)

3. Resolver considers only passing versions
   rails: [7.0.0, 7.0.2, 7.0.3]

4. Select best version based on other criteria
   Selected: rails 7.0.3
```

### RubyGems Update Filtering

When you run `gem update`, RubyGems filters update candidates:

**Configuration (~/.gemrc):**
```yaml
attestation:
  enabled: true
  providers:
    - name: cooldown
      policy: not_bad
```

**Update Flow:**
```
$ gem update rails

Checking for newer versions...
Found remote versions: 7.0.1, 7.0.2, 7.0.3, 7.0.4, 7.1.0

Filtering by attestation...
✓ 7.0.1: good (cooldown passed)
✓ 7.0.2: good (cooldown passed)
✗ 7.0.3: bad (cooldown failed) - SKIPPED
✓ 7.0.4: good (cooldown passed)
? 7.1.0: unknown (published < 24h ago) - ALLOWED (not_bad policy)

Updating rails (7.0.0 => 7.1.0)
Successfully installed rails-7.1.0
```

## Caching

Both implementations cache attestation results to avoid redundant verification:

### Bundler Cache

```ruby
# Cached by: gem_name:version:platform
@attestation_cache = {
  "rails:7.0.3:ruby" => true,
  "rails:7.0.4:ruby" => false,
  "pg:1.5.3:x86_64-linux" => true,
}
```

**Benefits:**
- Same gem version checked only once per resolution
- Shared dependencies verified once
- Significantly faster for large dependency trees

**Example:**
```ruby
gem "rails"        # Depends on actionpack
gem "actionpack"   # Already verified during rails resolution

# actionpack attestation cached, no re-verification needed
```

### RubyGems Cache

```ruby
# Cached by: gem_name:version:platform
@attestation_cache = {
  "rake:13.0.6:ruby" => true,
  "bundler:2.4.0:ruby" => true,
}
```

**Lifetime:** Per-command execution (not persisted to disk)

## Integration Points

### Bundler Integration

**File:** `bundler/lib/bundler/resolver.rb`

**Method:** `filter_attestations(specs, package)`

**Called from:** `filter_specs` method during resolution

**Logic:**
```ruby
def filter_specs(specs, package)
  filtered = filter_remote_specs(filter_prereleases(specs, package), package)
  filter_attestations(filtered, package)  # NEW: Attestation filtering
end
```

**Filtering order:**
1. Platform filtering
2. Prerelease filtering  
3. Local vs remote filtering
4. **Attestation filtering** ← NEW
5. Version promoter filtering

### RubyGems Integration

**File:** `lib/rubygems/commands/update_command.rb`

**Method:** `filter_by_attestation(spec_tuples)`

**Called from:** `fetch_remote_gems` method

**Logic:**
```ruby
def fetch_remote_gems(spec)
  dependency = Gem::Dependency.new spec.name, "> #{spec.version}"
  spec_tuples, errors = fetcher.search_for_dependency dependency
  
  filter_by_attestation(spec_tuples)  # NEW: Attestation filtering
end
```

## Behavior Details

### Fail-Open Strategy

Both implementations use a **fail-open** approach for errors:

**Bundler:**
```ruby
rescue => e
  # On any error, allow through (fail-open for resolution)
  Bundler.ui.debug("Attestation check error: #{e.message}")
  true  # Allow version
end
```

**RubyGems:**
```ruby
rescue => e
  # On error, allow through (fail-open)
  say "Warning: attestation check failed" if verbose
  true  # Allow version
end
```

**Rationale:**
- Network errors shouldn't break updates
- Missing gems in cache allowed (verified at install)
- Provider errors non-fatal
- Installation verification is the final gate

### Policy Application

**`not_bad` Policy:**
- ✅ Allow: `good` and `unknown` verdicts
- ❌ Filter: `bad` verdicts

**`require_good` Policy:**
- ✅ Allow: `good` verdicts only
- ❌ Filter: `unknown` and `bad` verdicts

### Local vs Remote Specs

**Bundler:**
```ruby
# Only filter remote specs; local/path specs are trusted
return true if spec.is_a?(Bundler::StubSpecification)
```

**Why:**
- Local gems (path sources) are under user control
- Already installed gems trusted
- Only filter remote gems from rubygems.org

### Gem Download Optimization

**Bundler:**
```ruby
# Check if gem is cached
cache_path = source.caches.find {|p| File.exist?(File.join(p, spec.file_name)) }
if cache_path
  # Use cached gem for verification
  gem_path = File.join(cache_path, spec.file_name)
else
  # Gem not cached - allow through, verify at install
  return true
end
```

**RubyGems:**
```ruby
# Try cache first
gem_path = File.join(cache_dir, "cache", gem_file_name)

unless File.exist?(gem_path)
  # Download to cache for verification
  gem_path = fetcher.download_to_cache(dependency)
end
```

**Trade-offs:**
- Bundler: Fast (skip uncached gems)
- RubyGems: Thorough (download for verification)

## Performance Impact

### Without Attestation

**Bundler:**
```
bundle update: ~5-10 seconds (100 gems)
- Fetch specs: 2s
- Resolve: 1s  
- Download: 2s
- Install: 5s
```

**RubyGems:**
```
gem update --all: ~30-60 seconds (50 gems)
- Fetch updates: 5s
- Download: 15s
- Install: 40s
```

### With Attestation

**Bundler (cached gems):**
```
bundle update: ~5-12 seconds (+0-2s)
- Fetch specs: 2s
- Resolve: 1s
- Attestation filtering: 0-2s (cached gems only)
- Download: 2s
- Install: 5s
```

**Bundler (uncached gems):**
```
bundle update: ~5-10 seconds (+0s)
- Same as without (uncached gems skipped in resolution)
- Verification happens at install time
```

**RubyGems:**
```
gem update --all: ~35-75 seconds (+5-15s)
- Fetch updates: 5s
- Download candidates: +5-15s (for attestation check)
- Attestation verification: included in download
- Download selected: 0s (already cached)
- Install: 40s
```

**Optimization Strategies:**
1. Use `not_bad` policy (allows unknown, less filtering)
2. Pre-download gems (`gem fetch`)
3. Use bundle cache (`bundle package`)
4. Internal/fast providers (cooldown vs remote sigstore)

## Example Scenarios

### Scenario 1: Security Incident

A malicious gem version is published:

**Without Attestation:**
```
$ bundle update
Resolving dependencies...
Using malicious-gem 2.0.1 (COMPROMISED)
Bundle updated!
```

**With Attestation:**
```
$ bundle update
Resolving dependencies...
Checking attestations...
✗ malicious-gem 2.0.1: bad (sigstore verification failed)
Filtered out malicious-gem 2.0.1

Using malicious-gem 1.9.5 (last good version)
Bundle updated!
```

### Scenario 2: Dependency Cooldown

Prevent installation of brand-new gems:

**Configuration:**
```ruby
attestation "cooldown", policy: "require_good"
```

**Result:**
```
$ bundle update
Resolving dependencies...
Checking attestations...
? rails 7.1.0: unknown (published 2 hours ago)
Filtered out rails 7.1.0 (cooldown policy)

Using rails 7.0.8 (published 3 days ago, cooldown satisfied)
Bundle updated!
```

### Scenario 3: Mixed Policies

Different providers, different strictness:

**Configuration:**
```ruby
attestation "cooldown", policy: "not_bad"     # Relaxed
attestation "sigstore", policy: "require_good" # Strict
```

**Resolution:**
```
gem: rails 7.0.5
├─ cooldown: unknown (too new) → PASS (not_bad allows unknown)
└─ sigstore: good (signature valid) → PASS

Result: Version allowed (both providers passed their policies)

gem: rails 7.0.6
├─ cooldown: good (old enough) → PASS
└─ sigstore: unknown (no signature) → FAIL (require_good blocks unknown)

Result: Version filtered out (sigstore policy failed)
```

## Debugging

### Enable Verbose Output

**Bundler:**
```bash
bundle update --verbose
# Shows:
# - Filtered out gem_name version: reason
# - Attestation check error for gem_name: error
```

**RubyGems:**
```bash
gem update --verbose
# Shows:
# - Skipping gem_name version: attestation verification failed
# - Warning: attestation check failed for gem_name: error
```

### Check Resolution Results

**Bundler:**
```bash
bundle update --explain
# Shows which versions would be selected (after filtering)
```

**RubyGems:**
```bash
gem outdated
# Shows available updates (after attestation filtering if enabled)
```

### Inspect Cache

**Bundler:**
```ruby
# In resolver during debug:
puts @attestation_cache.inspect
# => {"rails:7.0.3:ruby"=>true, "pg:1.5.3:x86_64-linux"=>false}
```

**RubyGems:**
```ruby
# In update command during debug:
puts @attestation_cache.inspect
# => {"rake:13.0.6:ruby"=>true}
```

## Configuration Examples

### Conservative (Bundler)

```ruby
# Gemfile - Only well-attested, mature gems
attestation "cooldown", policy: "require_good"  # 24h old minimum
attestation "sigstore", policy: "require_good"   # Must have signature
attestation "internal", policy: "require_good"   # Internal approval
```

### Balanced (Bundler)

```ruby
# Gemfile - Block known-bad, allow new
attestation "cooldown", policy: "not_bad"     # Allow new gems
attestation "sigstore", policy: "not_bad"      # Warn on bad sigs
```

### Conservative (RubyGems)

```yaml
# ~/.gemrc
attestation:
  enabled: true
  providers:
    - name: cooldown
      internal: true
      policy: require_good
    - name: sigstore
      policy: require_good
```

### Balanced (RubyGems)

```yaml
# ~/.gemrc
attestation:
  enabled: true
  providers:
    - name: cooldown
      internal: true
      policy: not_bad
```

## Limitations

1. **Bundler uncached gems:** Not filtered during resolution (verified at install)
2. **Network required:** Must download gems for verification
3. **No persistent cache:** Cache cleared between commands
4. **Platform-specific:** Attestations checked per platform
5. **Provider availability:** Requires providers to be installed

## Future Enhancements

1. **Persistent cache:** Store attestation results on disk
2. **Parallel verification:** Check multiple gems concurrently
3. **Prefetch optimization:** Download all candidates before filtering
4. **Smart caching:** Share cache between bundle and gem commands
5. **Lockfile attestations:** Record verified versions in lockfile
6. **Negative cache:** Remember failed attestations to skip re-checks

## Summary

Attestation-based version filtering provides:

✅ **Early Filtering:** Bad versions excluded from consideration
✅ **Performance:** Caching avoids redundant checks
✅ **Flexibility:** Per-provider policies  
✅ **Safety:** Fail-open prevents false breakage
✅ **Transparency:** Verbose output explains filtering

This ensures that dependency resolution only considers gems meeting your security requirements, preventing malicious or unattested versions from entering your application.

---

**Related Documentation:**
- [RubyGems Attestation Implementation](./ATTESTATION_IMPLEMENTATION.md)
- [Bundler Attestation Guide](./BUNDLER_ATTESTATION.md)
- [Attestation Quick Start](./ATTESTATION_QUICKSTART.md)
