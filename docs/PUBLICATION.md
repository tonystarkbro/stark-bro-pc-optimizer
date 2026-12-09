# Publishing the preview

1. Push the prepared branch `release/v5-preview` to `tonystarkbro/stark-bro-pc-optimizer`. Review the branch contents on GitHub.
2. Open **Releases → Draft a new release**. Choose the new tag `v5.0.0-preview.4`, target `release/v5-preview`, and title **STARK BRO PC OPTIMIZER v5.0 Preview 4**. Check that the release target is the verified branch commit.
3. Paste the release notes from [RELEASE.md](RELEASE.md). When pasting into GitHub, link directly to the release tag's README and verification record. Select **Pre-release**. GitHub generates a source archive for the tagged commit.
4. Save the draft, then publish when ready. Verify the pre-release label, tagged commit, release notes, and source download. Keep the v3.0 tag and release available as a fallback until the replacement has been verified.

For a stable release, complete a separate Windows 11 test run with synthetic files. Confirm that Windows cleanup honors the user's selections. A future duplicate removal implementation must also verify identity changes after preview, linked paths, hard links, open files, at least one retained copy, and restore behavior. Live Windows repair needs its own test. See the [verification record](VERIFICATION.md).
