# Security Policy

## Supported surfaces

Security reports are accepted for the current stable release and the `main`
branch of this repository. The reviewed surfaces are the iOS app under
`VexSign/`, the companion targets under `Platform/`, and the self-hosted
services under `Services/` (Web Manager and Cloud) when deployed with their
documented configuration.

## Reporting a vulnerability

Open a private security advisory on GitHub (Security → Advisories → Report a
vulnerability) rather than a public issue. Include the affected path or
release, the impact you observed and reproduction details. Do not attach
credentials, signing identities, provisioning profiles or device identifiers.

If a private advisory is unavailable, open an issue with the `[security]` title
prefix and enough context to reproduce, keeping exploit details out of the
public body until a fix ships.

## What is not a vulnerability

- Certificate or provisioning limits imposed by Apple (expiry, App ID counts,
  device counts). VexSign surfaces them; it does not bypass them.
- Installation behavior on stock iOS: there is no background installation, no
  JIT injection and no sandbox escape, and none will be added.
- Trust warnings for the self-hosted Web Manager's device-issued TLS identity:
  browsers and companions must trust that CA explicitly by design.

## Disclosure

Fixes land on `main` with a regression test before any advisory is published.
Credits go to the reporter unless they prefer otherwise. The rules for
credential handling, Keychain accessibility and diagnostic redaction that every
change must preserve are summarized in `README.md` and
`Docs/Architecture.md`; contribution mechanics are in `CONTRIBUTING.md`.
