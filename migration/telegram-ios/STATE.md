# Current migration checkpoint

Updated 2026-12-09.

Active branch: migration/telegram-ios (separate from native-baseline).
Official source pin: 20af340d9cd99445d83dc6928cff41c708ef6da7 / Telegram 12.9.3 / Xcode 26.6.
Current build code: 01d9b3c1141809c86502172d5baaba3bf5b89d9a.
Current run: https://github.com/gfdgfdfdgfdg/TGhost/actions/runs/48362962071

Previous run 48331032097 reached action 5901/5966 without compiler errors at cancellation; its 90-minute job budget expired and cache saved successfully. Current workflow budget is 180 minutes; unique per-run cache keys preserve incremental progress. Existing runner is standard macos-26-intel, not paid larger runner.

Current run has restored cache, installed Metal Toolchain, and is compiling. NO new official-base IPA verified yet. Do not start a duplicate build or recompile missing modules manually. Inspect this run first on resume, then errors or artifacts.

Packaging now bundles actual upstream/native dependency license and notice files rather than requiring a nonexistent legacy ThirdPartyLicenses resource. Python syntax checked locally. Device/real-account/calls tests have NOT run. Candidate remains com.testlab.tghost.upstream, leaving original TDLib app/data unchanged. Existing local changes from another agent were not reset or overwritten outside migration build scripts.
\n## EyeGram Control - 2026-12-12\n\nCloudflare Worker and D1 control plane deployed at `https://eyegram-control.fun-pay-traikmen.workers.dev`. Build 105 embeds `EyeGramControl.json` with the API endpoint; administrator identity is configured for `+79933234320`.\n