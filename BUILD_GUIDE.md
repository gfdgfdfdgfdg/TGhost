# Build guide

Existing workflow: .github/workflows/build-ios.yml (Build TGhost), standard macos-26-intel runner. No paid/larger runner introduced. Dependency pinned to Swiftgram/TDLibFramework 1.8.71-96f502d3. Bundle ID stays com.testlab.tghost; executable/product remains TGhost for packaging compatibility; display name is GHOSTGRAM.

On macOS:

```sh
cd ios
bash scripts/test-models.sh
brew install xcodegen
xcodegen generate
xcodebuild -resolvePackageDependencies -project TGhost.xcodeproj -scheme TGhost -clonedSourcePackagesDirPath build/SourcePackages
xcodebuild -project TGhost.xcodeproj -scheme TGhost -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath build -clonedSourcePackagesDirPath build/SourcePackages CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY= build
bash scripts/package-ipa.sh
```

Push main or ghostgram/** triggers the existing unsigned build workflow. Tags v* also publish releases; do not tag experimental builds as stable. Artifact remains TGhost-unsigned-ipa for compatibility. Validate ARM64, assets, Info.plist and checksum. Sideloadly installation still requires the user's signing account. Windows cannot run Xcode or iOS simulator.

Existing API configuration is retained at user request. Do not include values in logs/reports. Moving existing values to secrets is a future optional security task, not a prerequisite requested from the user. Source history still contains prior values; moving the current file alone would not erase history.
