# RubyGems Attestation - Quick Start Guide

## For End Users

### Enable Attestation

Edit `~/.gemrc` and add:

```yaml
attestation:
  enabled: true
  providers:
    - name: cooldown
      internal: true
      policy: not_bad
```

### Install Gems with Attestation

```bash
# Use configured attestation
gem install rails

# Temporarily enable attestation
gem install rails --attestation

# Temporarily disable attestation
gem install rails --no-attestation

# Override provider policy
gem install rails --attestation-policy cooldown=require_good
```

### Manage Attestation

```bash
# List available providers
gem attestation --list

# Verify a gem file
gem attestation --verify path/to/gem-1.0.0.gem

# Show current configuration
gem attestation --show-config
```

## For Provider Authors

### 1. Create Provider Gem

```ruby
# my-provider.gemspec
Gem::Specification.new do |spec|
  spec.name = "rubygems-attestation-myprovider"
  spec.version = "1.0.0"
  spec.summary = "My attestation provider"
  spec.executables = ["rubygems-attestation-myprovider"]
end
```

### 2. Implement Binary (Protocol v1)

```ruby
#!/usr/bin/env ruby

# Parse arguments
if ARGV != ["--stdin", "v1"]
  warn "Usage: rubygems-attestation-myprovider --stdin v1"
  exit 1
end

# Read checksums from stdin
checksums = []
$stdin.each_line do |line|
  checksums << line.strip
end

# Verify each checksum
checksums.each do |checksum|
  verdict = verify_checksum(checksum)
  
  # Output JSON verdict
  puts JSON.generate({
    checksum: checksum,
    verdict: verdict,  # "good", "unknown", or "bad"
    notes: "Explanation here"
  })
end

def verify_checksum(checksum)
  # Your verification logic here
  # Return "good", "unknown", or "bad"
end
```

### 3. Test Your Provider

```bash
# Test manually
echo "SHA256:abc123..." | rubygems-attestation-myprovider --stdin v1

# Expected output (one JSON object per line):
# {"checksum":"SHA256:abc123...","verdict":"good","notes":"Verified"}
```

### 4. Publish Your Provider

```bash
gem build rubygems-attestation-myprovider.gemspec
gem push rubygems-attestation-myprovider-1.0.0.gem
```

## Policy Types

### `not_bad` (Recommended)
- ✅ Allows: `good` and `unknown`
- ❌ Blocks: `bad`
- Use case: Gradual adoption, don't block unverified gems

### `require_good` (Strict)
- ✅ Allows: `good` only
- ❌ Blocks: `unknown` and `bad`
- Use case: High-security environments, only verified gems

## Configuration Examples

### Basic Setup
```yaml
attestation:
  enabled: true
  providers:
    - name: cooldown
      internal: true
      policy: not_bad
```

### Multiple Providers
```yaml
attestation:
  enabled: true
  timeout: 30
  providers:
    - name: cooldown
      internal: true
      policy: not_bad
    - name: sigstore
      policy: require_good
    - name: corporate
      binary: /opt/attestation/corporate
      policy: require_good
```

### Development Environment (Relaxed)
```yaml
attestation:
  enabled: true
  providers:
    - name: cooldown
      internal: true
      policy: not_bad
```

### Production Environment (Strict)
```yaml
attestation:
  enabled: true
  providers:
    - name: cooldown
      internal: true
      policy: require_good
    - name: sigstore
      policy: require_good
```

## Troubleshooting

### Attestation Verification Failed

```bash
# Check provider status
gem attestation --list

# Verify gem manually
gem attestation --verify path/to/gem.gem

# Check configuration
gem attestation --show-config

# Force install (bypass attestation)
gem install GEMNAME --force
```

### Provider Not Found

```bash
# List available providers
gem attestation --list

# Install missing provider
gem install rubygems-attestation-providername
```

### Timeout Issues

Increase timeout in `~/.gemrc`:
```yaml
attestation:
  enabled: true
  timeout: 60  # seconds
  providers:
    - name: slowprovider
      policy: not_bad
```

## Best Practices

### For Users
1. Start with `not_bad` policy for gradual adoption
2. Use multiple providers for defense in depth
3. Keep provider gems updated
4. Test configuration before enabling globally
5. Use `--force` only when necessary

### For Organizations
1. Deploy internal attestation provider
2. Use `require_good` policy in production
3. Document approved providers for teams
4. Monitor attestation failures
5. Maintain provider infrastructure

### For Provider Authors
1. Follow protocol v1 specification exactly
2. Return verdicts for ALL input checksums
3. Handle errors gracefully (return `unknown`)
4. Implement timeout handling
5. Document provider behavior clearly
6. Provide troubleshooting guide

## Getting Help

- Documentation: `/home/raggi/src/github.com/ruby/rubygems/ATTESTATION_IMPLEMENTATION.md`
- RubyGems Guide: https://guides.rubygems.org/
- Issue Tracker: https://github.com/rubygems/rubygems/issues

## Example: Using the Cooldown Provider

```bash
# View available providers
$ gem attestation --list
Available attestation providers:

  ✓ cooldown (internal)
      Dependency cooldown strategy (24h delay)

# Configure in ~/.gemrc
$ cat >> ~/.gemrc << EOF
attestation:
  enabled: true
  providers:
    - name: cooldown
      internal: true
      policy: not_bad
EOF

# Install a gem (attestation happens automatically)
$ gem install rails
...
Verifying attestations for rails-7.0.0...
  ✓ cooldown: unknown (Cooldown provider requires gem metadata)
Installation complete

# Verify a specific gem file
$ gem attestation --verify rails-7.0.0.gem
Verifying attestations for rails-7.0.0.gem...

  ✓ cooldown: unknown (Cooldown provider requires gem metadata)

✓ All attestation checks passed
```

## Summary

RubyGems attestation provides:
- 🔒 Supply-chain security through pluggable verification
- 🔌 Extensible architecture for third-party providers
- ⚙️ Flexible policies per provider
- 🚀 Easy integration with existing workflows
- 📦 No changes to .gem file format
- ✅ Backward compatible (disabled by default)

Get started today by enabling attestation in your `~/.gemrc`!
