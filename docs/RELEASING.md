# Releasing

A release is a disk image holding the screen saver and the preview app, signed with a Developer
ID and notarized by Apple so that other people's Macs will open it. GitHub Actions makes it when
a version tag is pushed.

## Making a release

1. Make sure `main` is what you want to ship, and that its checks passed.
2. Tag it and push the tag. The version is the tag without its `v`:

   ```sh
   git switch main && git pull
   git tag v1.2.0
   git push origin v1.2.0
   ```

3. Watch the **Release** workflow. It builds both targets at that version, signs them, has
   Apple notarize the disk image (a few minutes, usually), checks that Gatekeeper accepts it,
   and publishes a GitHub release with `DigitalRain-1.2.0.dmg`, its SHA-256, and notes
   generated from the pull requests merged since the last release.

If it fails, nothing is published. Fix the cause, then run the failed workflow again from the
Actions page; the tag doesn't need to move. Apple's notarization log, which says what it
objected to, is printed in the **Build, sign and notarize** step.

Pick version numbers by [Semantic Versioning](https://semver.org): the commit types since the
last release tell you which part to raise (`fix` → patch, `feat` → minor, `!` → major).

## One-time setup

You need a paid Apple Developer Program membership. The workflow reads five repository secrets
(Settings › Secrets and variables › Actions).

### The signing certificate

| Secret | What it is |
| --- | --- |
| `DEVELOPER_ID_CERTIFICATE_P12` | A **Developer ID Application** certificate and its private key, as a base64-encoded `.p12` |
| `DEVELOPER_ID_CERTIFICATE_PASSWORD` | The password you gave the `.p12` when exporting it |

1. In Xcode: Settings › Accounts › your team › Manage Certificates › **+** › Developer ID
   Application. (Only the account holder can create this kind.) An "Apple Development"
   certificate won't do: it is for running on your own devices.
2. In Keychain Access, find it under My Certificates, expand it to check the private key is
   there, right-click and export it as a `.p12` with a password.
3. Put it in the secrets, straight from the terminal so it never lands in a file you might
   commit:

   ```sh
   base64 -i DeveloperID.p12 | gh secret set DEVELOPER_ID_CERTIFICATE_P12
   gh secret set DEVELOPER_ID_CERTIFICATE_PASSWORD
   ```

4. Delete the `.p12`.

### The notarization key

| Secret | What it is |
| --- | --- |
| `NOTARY_KEY_P8` | The contents of an App Store Connect API key (`AuthKey_XXXXXXXXXX.p8`) |
| `NOTARY_KEY_ID` | That key's ID |
| `NOTARY_ISSUER_ID` | Your team's issuer ID, shown above the list of keys |

1. In [App Store Connect](https://appstoreconnect.apple.com/access/integrations/api), under
   Users and Access › Integrations › Team Keys, make a key with the **Developer** role.
2. Download it (you can only do so once), then:

   ```sh
   gh secret set NOTARY_KEY_P8 < AuthKey_XXXXXXXXXX.p8
   gh secret set NOTARY_KEY_ID
   gh secret set NOTARY_ISSUER_ID
   ```

The certificate lasts five years. When it expires, replace the two certificate secrets;
releases already published keep working.

## Trying it without releasing

```sh
scripts/package.sh 1.2.0
```

builds `build/release/DigitalRain-1.2.0.dmg` signed ad hoc, which is enough to check what goes
into it. Set `SIGNING_IDENTITY` (and the `NOTARY_` variables described at the top of the
script) to sign and notarize from your own Mac.

A pull request that changes the packaging script or the release workflow runs the same
rehearsal on GitHub and keeps the disk image as a build artifact.

## What is and isn't covered

- Both bundles are universal (Apple silicon and Intel), though only Apple silicon has been
  run directly: the Intel half has been run under Rosetta, not on an Intel Mac.
- Both bundles are signed with the hardened runtime. The preview app carries one entitlement,
  for the camera (the mirror effect).
- The notarization ticket is stapled to the disk image, so it opens without a network
  connection. The bundles inside are covered by the same notarization, but a Mac checks them
  with Apple online the first time they are opened.
- There is no updater: people get a new version by downloading it.
