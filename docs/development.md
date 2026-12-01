# Build and maintain Moon A2UI

Use the pinned MoonBit compiler listed in the README and Node.js 25.9.0 for the browser example and TypeScript benchmark. The packaging smoke command uses Unix `mktemp` and `unzip`. Core protocol and state behavior must remain shared between Native and JavaScript.

## Check a change

Run the smallest relevant package or test file while developing. Before packaging, run the standard checks:

```sh
moon fmt --check
moon test --target native
moon test --target js
moon info --target native
moon info --target js
moon run --target native scripts/sdk-smoke.mbtx
```

The SDK smoke script packages the module, extracts it into a separate workspace and executes independent Native and JavaScript consumers. It writes the verified archive under `_build/verified-sdk`. Set `TMPDIR` when a particular temporary-storage location is required.

With the local Native service running, check its business-error response and recovery:

```sh
moon run --target native scripts/check-native-demo.mbtx
```

## Verify a published module

After publishing, run an independent consumer against the public registry:

```sh
moon run --target native scripts/registry-smoke.mbtx 0.1.1
```

The script uses an empty home and package cache, confirms that the isolated profile is not authenticated, installs the requested version from Mooncakes and runs Native and JavaScript consumers. It removes its temporary workspace when finished. `MOON_HOME` must point to the installed toolchain.

## Reproduce the performance comparison

Install the browser example's locked dependencies first, then run from the repository root:

```sh
moon run scripts/benchmark.mbtx 30000 10000 7
```

Arguments are measured iterations, warm-up iterations and sample count. Native and JavaScript run the same MoonBit program; the reference program uses the public `@a2ui/web_core/v1_0` interface. Both paths parse the same JSON strings, apply the same state changes, reject an invalid component and verify the final state. Data updates and component replacement are measured separately. Keep the machine free of concurrent builds during sampling and retain every sample.

## Check the pinned official cases

Use the A2UI source revision linked in the README. Supply its `specification/v1_0/test/cases` directory and an output path:

```sh
moon run scripts/check-conformance.mbtx /path/to/a2ui/specification/v1_0/test/cases /path/to/results.json
```

The runner uses public message and catalog APIs. For the official RPC fixture groups, it registers the testing catalog under the Basic catalog ID used by those fixtures, matching the upstream test catalog alias. It does not rewrite messages or expected results. A mismatch or an unsupported case produces a nonzero exit status.

## Refresh upstream definitions

`scripts/embed-schemas.mbtx` embeds protocol schemas and the Basic catalog from a pinned A2UI checkout. Keep upstream notices when refreshing them. `internal/jsonschema/README.md` describes the separate vendored validator and its reproducible patch. Update dependency versions and behavioral checks together rather than editing downloaded package caches.
