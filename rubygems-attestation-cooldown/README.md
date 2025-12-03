# rubygems-attestation-cooldown

A reference implementation of a RubyGems attestation provider that implements the "dependency cooldown" strategy.

## What is Dependency Cooldown?

This attestation provider helps protect against supply-chain attacks by implementing a waiting period for newly published gems. It returns:

- **`unknown`** for gems published less than 24 hours ago
- **`good`** for gems published 24+ hours ago

This gives the Ruby community time to identify and report malicious packages before they are widely adopted.

## Installation

```bash
gem install rubygems-attestation-cooldown
```

## Usage

This gem provides a binary that implements the RubyGems attestation provider protocol v1. It is invoked automatically by RubyGems when attestation verification is enabled.

### Configuration

Add to your `~/.gemrc`:

```yaml
attestation:
  enabled: true
  providers:
    - name: cooldown
      policy: not_bad
```

### Manual Testing

You can test the provider manually:

```bash
echo "SHA256:abc123..." | rubygems-attestation-cooldown --stdin v1
```

Output:
```json
{"checksum":"SHA256:abc123...","verdict":"unknown","notes":"Cooldown provider cannot verify by checksum alone (requires gem metadata)"}
```

## Protocol

This provider implements the RubyGems attestation provider protocol v1:

- **Input**: Line-delimited checksums on stdin (format: `SHA256:hexdigest`)
- **Output**: Line-delimited JSON verdicts on stdout

Each JSON verdict contains:
- `checksum`: The checksum that was verified
- `verdict`: One of `"good"`, `"unknown"`, or `"bad"`
- `notes`: Human-readable explanation

## Policies

When configuring this provider, you can choose from two policy types:

- **`not_bad`**: Allow installation of gems with `good` or `unknown` verdicts (recommended)
- **`require_good`**: Only allow gems with `good` verdicts (blocks newly published gems)

## Limitations

The current implementation returns `unknown` for all checksums because the RubyGems attestation protocol v1 only provides checksums, not gem names/versions. A future enhancement would:

1. Integrate with RubyGems.org's attestation API
2. Maintain a local database mapping checksums to gems
3. Extend the protocol to include gem metadata

## License

This gem is released under the MIT License. See LICENSE.txt for details.
