# Bundler Attestation Support

## Overview

Bundler now supports attestation verification during `bundle install` and `bundle update`. This allows you to specify attestation providers and policies directly in your `Gemfile`, ensuring that all gems meet your security requirements before installation.

## Gemfile DSL

### Basic Usage

Add attestation providers to your `Gemfile`:

```ruby
source "https://rubygems.org"

gem "rails"
gem "pg"

# Configure attestation providers
attestation "cooldown", policy: "not_bad"
attestation "sigstore", policy: "require_good"
```

### Attestation Method

```ruby
attestation provider_name, policy: "not_bad", **options
```

**Parameters:**
- `provider_name` (Symbol/String, required): Name of the attestation provider
- `policy` (String, optional): Policy type - `"not_bad"` (default) or `"require_good"`
- `**options`: Additional provider-specific options (e.g., `binary: "/path/to/binary"`)

### Policy Types

#### `not_bad` (Recommended)
- ✅ Allows: `good` and `unknown` verdicts
- ❌ Blocks: `bad` verdicts
- Use case: Gradual adoption, don't block unverified gems

#### `require_good` (Strict)
- ✅ Allows: `good` verdicts only
- ❌ Blocks: `unknown` and `bad` verdicts  
- Use case: High-security environments

### Examples

**Single Provider:**
```ruby
attestation "cooldown", policy: "not_bad"
```

**Multiple Providers:**
```ruby
attestation "cooldown", policy: "not_bad"
attestation "sigstore", policy: "require_good"
attestation "corporate", policy: "require_good", binary: "/opt/attestation/bin"
```

**With Custom Options:**
```ruby
attestation "sigstore", 
            policy: "require_good",
            binary: "/usr/local/bin/sigstore-verify",
            timeout: 60
```

## Bundle Configuration

### Enable/Disable Attestation

```bash
# Enable attestation verification
bundle config set attestation_enabled true

# Disable attestation verification
bundle config set attestation_enabled false

# Check current setting
bundle config get attestation_enabled
```

### Set Default Policy

```bash
# Set a default policy (applies if not specified in Gemfile)
bundle config set attestation_policy require_good
```

### Configuration Files

Settings are stored in:
- **Local:** `.bundle/config` (project-specific)
- **Global:** `~/.bundle/config` (user-wide)

### Environment Variables

```bash
# Enable attestation via environment variable
export BUNDLE_ATTESTATION_ENABLED=true

# Set policy via environment variable
export BUNDLE_ATTESTATION_POLICY=require_good
```

## Installation with Attestation

### Normal Installation

```bash
# Uses attestation configuration from Gemfile
bundle install
```

Output with attestation:
```
Fetching gem metadata from https://rubygems.org/
Installing rails 7.0.0
Verifying attestations...
  ✓ cooldown: unknown (Cooldown provider requires gem metadata)
  ✓ sigstore: good (Signature verified)
Bundle complete!
```

### Update with Attestation

```bash
bundle update
```

Attestation verification runs automatically during updates, applying the same policies as install.

## Behavior

### When Attestation Fails

If any provider returns a verdict that fails its policy, installation is blocked:

```
Fetching gem metadata from https://rubygems.org/
Installing rails 7.0.0
Verifying attestations...
  ✓ cooldown: good (Cooldown period satisfied)
  ✗ sigstore: bad (Signature verification failed)

Attestation verification failed for rails:
  sigstore: Verdict is 'bad' but policy requires 'not_bad'

Installation aborted.
```

### When No Providers Configured

If your Gemfile doesn't specify any attestation providers, no verification occurs:

```ruby
source "https://rubygems.org"
gem "rails"
# No attestation providers configured - verification skipped
```

### Priority Order

1. **Gemfile DSL**: `attestation` statements in Gemfile
2. **Bundle Config**: `bundle config set attestation_*`
3. **Environment**: `BUNDLE_ATTESTATION_*` variables
4. **Default**: Attestation disabled

## Integration with RubyGems

Bundler's attestation support uses the underlying RubyGems attestation infrastructure:

```ruby
# RubyGems providers are automatically available
attestation "cooldown", policy: "not_bad"  # Uses RubyGems internal provider
```

Any provider installed as a RubyGems package (e.g., `rubygems-attestation-sigstore`) is automatically available to Bundler.

## Provider Installation

### Install Provider Gems

```bash
# Install an external attestation provider
gem install rubygems-attestation-sigstore

# Provider becomes available to both gem and bundle commands
bundle install  # Will use sigstore if configured
```

### List Available Providers

```bash
# List all installed providers
gem attestation --list
```

## Complete Example

### Development Environment

```ruby
# Gemfile
source "https://rubygems.org"

gem "rails", "~> 7.0"
gem "pg"
gem "redis"

# Relaxed attestation for development
attestation "cooldown", policy: "not_bad"
```

### Staging Environment

```ruby
# Gemfile
source "https://rubygems.org"

gem "rails", "~> 7.0"
gem "pg"
gem "redis"

# Moderate attestation for staging
attestation "cooldown", policy: "require_good"
attestation "sigstore", policy: "not_bad"
```

### Production Environment

```ruby
# Gemfile
source "https://rubygems.org"

gem "rails", "~> 7.0"
gem "pg"
gem "redis"

# Strict attestation for production
attestation "cooldown", policy: "require_good"
attestation "sigstore", policy: "require_good"
attestation "corporate", policy: "require_good"
```

## Troubleshooting

### Attestation Verification Slow

Increase timeout in Gemfile:

```ruby
attestation "slowprovider", policy: "not_bad", timeout: 120
```

### Provider Not Found

```bash
# Check if provider is installed
gem attestation --list

# Install missing provider
gem install rubygems-attestation-providername
```

### Disable Temporarily

```bash
# Disable for single install
bundle config set --local attestation_enabled false
bundle install

# Re-enable
bundle config unset attestation_enabled
```

### Skip Attestation for Specific Gems

Currently not supported. Attestation applies to all gems. Use `--force` carefully:

```bash
# Not recommended: bypasses all security checks
bundle install --force
```

## Best Practices

### 1. Start with `not_bad` Policy

```ruby
# Allow unknown verdicts initially
attestation "cooldown", policy: "not_bad"
```

### 2. Use Multiple Providers

```ruby
# Defense in depth
attestation "cooldown", policy: "not_bad"
attestation "sigstore", policy: "not_bad"
```

### 3. Environment-Specific Configuration

Use different policies per environment:
- Development: `not_bad` (permissive)
- Production: `require_good` (strict)

### 4. Keep Providers Updated

```bash
# Regularly update provider gems
gem update rubygems-attestation-cooldown
gem update rubygems-attestation-sigstore
```

### 5. Monitor Attestation Failures

Log and alert on attestation failures in CI/CD:

```bash
bundle install 2>&1 | tee bundle.log
grep "Attestation verification failed" bundle.log && exit 1
```

## CI/CD Integration

### GitHub Actions

```yaml
name: Bundle Install with Attestation
on: [push]
jobs:
  install:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v2
      - uses: ruby/setup-ruby@v1
        with:
          ruby-version: 3.2
      - name: Install attestation providers
        run: |
          gem install rubygems-attestation-cooldown
          gem install rubygems-attestation-sigstore
      - name: Bundle install with attestation
        run: bundle install
```

### GitLab CI

```yaml
bundle_install:
  image: ruby:3.2
  before_script:
    - gem install rubygems-attestation-cooldown
    - gem install rubygems-attestation-sigstore
  script:
    - bundle config set attestation_enabled true
    - bundle install
```

## Comparison with gem install

| Feature | `gem install` | `bundle install` |
|---------|--------------|------------------|
| Config Source | `~/.gemrc` | `Gemfile` + `.bundle/config` |
| Provider Config | Global only | Per-project + global |
| Command-line Override | `--attestation` | Config only |
| Multiple Providers | ✅ Yes | ✅ Yes |
| Per-gem Policies | ❌ No | ❌ No |

## Security Considerations

1. **Trust Your Providers**: Only configure providers you trust
2. **Verify Provider Gems**: Check provider gem signatures before installing
3. **Use Multiple Providers**: Defense in depth approach
4. **Production Strictness**: Use `require_good` in production
5. **Monitor Failures**: Alert on attestation failures
6. **Keep Updated**: Regularly update provider gems

## Limitations

1. **No per-gem policies**: Policies apply to all gems
2. **No policy inheritance**: Each environment needs explicit configuration
3. **Provider must be pre-installed**: Can't install providers during `bundle install`
4. **No caching**: Attestations re-verified on each install

## Future Enhancements

- Per-gem attestation requirements
- Attestation caching
- Policy inheritance
- Auto-install providers
- Attestation lockfile tracking

## Related Documentation

- [RubyGems Attestation Implementation](./ATTESTATION_IMPLEMENTATION.md)
- [RubyGems Attestation Quick Start](./ATTESTATION_QUICKSTART.md)
- [Provider Author Guide](./ATTESTATION_QUICKSTART.md#for-provider-authors)

## Getting Help

- Check provider status: `gem attestation --list`
- Verify gem manually: `gem attestation --verify path/to/gem.gem`
- Bundler docs: https://bundler.io/
- RubyGems docs: https://guides.rubygems.org/

---

**Status**: ✅ Implemented and ready for use

**Introduced in**: RubyGems 4.0.0
