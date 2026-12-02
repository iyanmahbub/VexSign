# Library maintenance and LiveContainer device checks

Use a physical iPhone and record the tested commit, IPA SHA-256, OS and host
versions, installation route, and which cases were exercised. Keep pairing
records, account tokens, private keys, passwords, and transfer URLs out of
reports. Simulator tests and source checks do not replace these observations.

## LiveContainer and LiveContainer 2

1. With neither host installed, verify no external guest target is offered.
   Install the hosts one at a time and then together. In **Settings → LiveContainer**,
   verify that the preferred target orders only detected options.
2. Open an IPA from Files, and import a different one with Quick Sign. The
   preference may put guest import first, but no file leaves VexSign until
   explicitly approved. Verify the normal Library/duplicate review still works
   and Apple Account mode does not suggest guest import for new IPAs.
3. From Library, send a signed and an unsigned app to each host. Use a package
   containing Bengali and decomposed Unicode resource names. Verify the host
   receives the intended IPA, with one app under literal `Payload/`, and imports
   it on its own screen. VexSign reports handoff, not installation or launch.
4. Cancel or dismiss incoming review, lock an app before handoff, and leave a
   transfer unclaimed until it expires. No later request should deliver a copy
   without a fresh review. Exercise an approved transfer while VexSign moves to
   the background; iOS background execution is bounded and best-effort.
5. In Certificate Vault, choose **Export for LiveContainer** with a compatible
   host profile and a new password. Verify the ZIP contains only the encrypted
   `.p12` and original `.mobileprovision`, that the password is required, and
   the host accepts the matching identity. Cancel the share and test an expired
   or different-team profile; neither should leave a persistent export.

## Refresh, signer continuity, and storage

1. Verify no original is retained by default. Enable **Keep Originals for
   Refresh**, import an IPA, and verify refresh can stage its exact bytes.
   Lower the storage cap until the oldest original is evicted. Disable the
   setting and verify only originals are removed; signed/unsigned apps, exports,
   and source URLs stay intact. Export an IPA and a Library backup before
   disabling and verify neither includes the retained original sidecar.
2. With a later-expiring profile for the same leaf, identifier, version, build,
   and entitlement scope, select **Refresh from Original IPA**. Evict the
   original after selecting it: the operation must not substitute a different
   source. Without an original, test the signed-copy route in the
   [Apple Account procedure](apple-account.md).
3. Stop before and after handoff. The former cancels; the latter remains
   unconfirmed and asks you to check the device. There is no automatic retry or
   uninstall. Test an explicit device refusal separately from a timeout or
   disconnect using the [paired procedure](paired-installation.md).
4. Remove the prior signing identity or replace a saved preference with a
   different certificate. Repeat Install, Auto Sign, and Update All must not
   silently use the new signer. Revoke an unattended grant during a run and
   verify it cannot authorize subsequent signing or enqueueing.
5. With a revoked leaf and a compatible replacement, run **Certificate
   Self-Heal**. Verify the original Library copy remains and the new one is
   saved separately. Check the new identity before considering installation:
   iOS may not accept a different signer as an update or preserve app data.
