{
  apple-sdk_26,
  lib,
  swiftPackages,
}:

let
  version = "1.1.0";
  buildVersion = "2";
  bundleId = "me.sandydoo.xdr-boost";
  widgetBundleId = "${bundleId}.widget";
in
# Metadata.appintents is pre-extracted via Xcode's `appintentsmetadataprocessor`
# (`make metadata`) so this derivation builds purely in Nix.
#
# The bundle is installed under $out/share/xdr-boost/XDRBoost.app rather than
# $out/Applications so nix-darwin does not copy an unsigned duplicate into
# /Applications/Nix Apps. The darwin module copies and signs it with a local
# Apple Development certificate during activation.
swiftPackages.stdenv.mkDerivation {
  pname = "xdr-boost";
  inherit version;

  src = lib.fileset.toSource {
    root = ./..;
    fileset = lib.fileset.unions [
      ../Sources
      ../Resources
    ];
  };

  nativeBuildInputs = [ swiftPackages.swift ];
  buildInputs = [ apple-sdk_26 ];

  env.MACOSX_DEPLOYMENT_TARGET = "26.0";

  buildPhase = ''
    runHook preBuild

    sdk="${apple-sdk_26}/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"

    swiftc -O \
      -swift-version 6 \
      -parse-as-library \
      -target arm64-apple-macos26.0 \
      -sdk "$sdk" \
      -module-name XDRBoost \
      -o XDRBoost \
      Sources/Shared/XDRIPC.swift \
      Sources/App/XDRController.swift \
      Sources/App/SettingsView.swift \
      Sources/App/XDRBoostApp.swift \
      -framework Cocoa -framework MetalKit -framework Metal -framework ServiceManagement -framework SwiftUI -framework WidgetKit

    swiftc -O \
      -swift-version 6 \
      -parse-as-library \
      -application-extension \
      -target arm64-apple-macos26.0 \
      -sdk "$sdk" \
      -module-name XDRBoostWidget \
      -Xlinker -e -Xlinker _NSExtensionMain \
      -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
      -Xlinker -rpath -Xlinker @executable_path/../../../../Frameworks \
      -o XDRBoostWidget \
      Sources/Shared/XDRIPC.swift \
      Sources/Widget/XDRBoostIntents.swift \
      Sources/Widget/XDRBoostControls.swift \
      Sources/Widget/XDRBoostSliderWidget.swift \
      Sources/Widget/XDRBoostWidgetBundle.swift

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    app="$out/share/xdr-boost/XDRBoost.app"
    appex="$app/Contents/PlugIns/XDRBoostWidget.appex"

    mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$appex/Contents/MacOS" "$appex/Contents/Resources" "$out/bin"

    install -m755 XDRBoost "$app/Contents/MacOS/XDRBoost"
    install -m644 Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
    install -m755 XDRBoostWidget "$appex/Contents/MacOS/XDRBoostWidget"
    cp -R Resources/Metadata.appintents "$appex/Contents/Resources/Metadata.appintents"

    substitute Resources/App-Info.plist "$app/Contents/Info.plist" \
      --replace-fail '$(DEVELOPMENT_LANGUAGE)' en \
      --replace-fail '$(EXECUTABLE_NAME)' XDRBoost \
      --replace-fail '$(PRODUCT_BUNDLE_IDENTIFIER)' '${bundleId}' \
      --replace-fail '$(PRODUCT_NAME)' XDRBoost \
      --replace-fail '$(MARKETING_VERSION)' '${version}' \
      --replace-fail '$(CURRENT_PROJECT_VERSION)' '${buildVersion}' \
      --replace-fail '$(MACOSX_DEPLOYMENT_TARGET)' '26.0'

    substitute Resources/Widget-Info.plist "$appex/Contents/Info.plist" \
      --replace-fail '$(DEVELOPMENT_LANGUAGE)' en \
      --replace-fail '$(EXECUTABLE_NAME)' XDRBoostWidget \
      --replace-fail '$(PRODUCT_BUNDLE_IDENTIFIER)' '${widgetBundleId}' \
      --replace-fail '$(PRODUCT_NAME)' XDRBoostWidget \
      --replace-fail '$(MARKETING_VERSION)' '${version}' \
      --replace-fail '$(CURRENT_PROJECT_VERSION)' '${buildVersion}' \
      --replace-fail '$(MACOSX_DEPLOYMENT_TARGET)' '26.0'

    install -m644 Resources/Widget.entitlements "$out/share/xdr-boost/Widget.entitlements"
    ln -s "$app/Contents/MacOS/XDRBoost" "$out/bin/xdr-boost"

    runHook postInstall
  '';

  meta = {
    description = "Headless macOS XDR brightness booster with Control Center controls and segmented brightness widget";
    homepage = "https://github.com/sandydoo/xdr-boost";
    license = lib.licenses.mit;
    platforms = [ "aarch64-darwin" ];
    mainProgram = "xdr-boost";
  };
}
