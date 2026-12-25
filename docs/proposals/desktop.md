# Desktop preview scope

**Decision pending human review.** [The optional exporter](../desktop.md) provides local packages without changing gameplay, contributor access, the verification command or release criteria.

The initial examples target Linux x86-64, Windows x86-64 and universal macOS because Godot supplies matching release templates in its standard 4.7.2 archive. The script verifies that archive's digest to pair the existing editor version with known templates. Other engines, custom builds and additional architectures can continue to use independent build paths. A future template update needs a fresh upstream checksum and a review of the engine notices.

If the team later proposes a required desktop release check, compare local clean-install results and native launch failures with the cost of downloading the template archive and maintaining native runners. Alternatives include continuing manual checks, keeping automatic exports optional or adding more architectures as testers become available. Source-only contributors can continue using the existing editor tests. No additional gate is requested here.

For review, record the executable version, archive checksum, operating system, CPU and first failed journey step. A universal binary header does not prove a launch on a Mac. The built-in macOS ad hoc signature is local and does not attest to a developer identity. Downloads may be blocked by local policy. Publisher certificates and notarization would need separate decisions and credentials. The optional GitHub workflow attaches preview artifacts to a manual run and verifies the packaged programs using existing runners. It does not publish a release or create a branch rule. Removing the optional presets and packaging scripts leaves the game and its saves unchanged.
