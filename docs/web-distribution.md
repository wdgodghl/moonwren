# Web distribution and retained licenses

MoonWren remains Apache-2.0. Redistributed portions adapted from Wren 0.4.0
remain subject to its MIT notice, including its copyright, permission, and
disclaimer text. Merely keeping that text in the source repository does not
put it in a separately published web distribution.

The canonical Wren notice is
[`THIRD_PARTY_LICENSES/Wren-LICENSE.txt`](../THIRD_PARTY_LICENSES/Wren-LICENSE.txt),
copied from Wren tag `0.4.0`. The MoonBit core license and complete notices are
copied from the pinned `1.0.0-rc1+3c0520448` core distribution. They also retain
that library's upstream notices.

## Assembly

```text
./tools/build-web-demo.ps1 -Profile release -Destination .tmp/pages
node tools/check-web-distribution.mjs .tmp/pages --self-test
./tools/check-web-sdk-package.ps1
```

Local builds and Pages both use `assemble-web-dist.ps1`. It copies the actual
compiled JavaScript for the requested profile and retains complete LICENSE,
NOTICE, and THIRD_PARTY_LICENSES files beside the static assets. The JavaScript
starts with a complete license-and-notice banner, including the full Wren MIT
text, so a separately downloaded runtime also retains the notices.

The HTML page contains the full Wren MIT text under its open-source notices
section, with direct links to every distributed notice. `npm pack` runs the
same assembly in its prepack hook; the SDK archive explicitly includes the
licenses and notices along with its compiled runtime and wrappers.

## Verification

The distribution verifier checks complete texts against their canonical files
and pins the canonical Wren MIT text's checksum. Its negative checks reject a
missing MIT file, a stripped JavaScript banner, or truncated HTML or license
text. The SDK check extracts a real `npm pack` archive and executes its bundled
runtime, including the built-in `random` module.

Pages browser tests serve the assembled deployment directory. After deployment,
they fetch the published assets and license URLs over HTTP, compare the full
texts, and open the visible notices section. License changes and packaging
script changes trigger Pages deployment as well as the normal CI checks.
