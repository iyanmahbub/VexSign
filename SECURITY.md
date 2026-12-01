# Security Policy

## Reporting a Vulnerability
If you discover a security vulnerability in VexSign, please report it responsibly by opening a private security advisory on GitHub at `https://github.com/iyanmahbub/VexSign/security/advisories/new`.

Do not include certificates, private keys, `.p12` passwords, or provisioning profiles in public issues.

## Security Guarantees
- **On-Device Signing:** Local signing keeps `.p12` certificates and private keys on-device.
- **Archive Validation:** `IPAExtractor` validates all archive entries against path traversal and symlink escapes before extraction.
- **Local TLS:** Web Manager and OTA installation use a device-specific TLS identity.
