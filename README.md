# XDR Boost

Headless macOS XDR brightness booster (up to 1600 nits) with native Control Center controls, an interactive segmented brightness slider widget, and a SwiftUI settings window.

## Included Widgets

- **XDR Boost Toggle** (Control Center): On/off toggle configurable per brightness preset (`Last Used`, `1.5x`, `2.0x`, `3.0x`, `4.0x`). Add multiple toggles to have dedicated buttons for different brightness levels.
- **XDR Boost Stepper** (Control Center): Cycles through `Off → 1.5x → 2.0x → 3.0x → 4.0x → Off`.
- **XDR Brightness Slider** (Notification Center / Desktop): Interactive segmented brightness slider (`Off | 1.5x | 2.0x | 3.0x | 4.0x`) in small and medium sizes.

## Nix / nix-darwin

Add as a flake input and import `darwinModules.default`:

```nix
{
  inputs.xdr-boost = {
    url = "github:sandydoo/xdr-boost";
    inputs.nixpkgs.follows = "nixpkgs";
  };
}
```

```nix
programs.xdr-boost = {
  enable = true;
  autostart = true;
};
```

macOS requires WidgetKit/ControlWidget extensions to be signed with a real Apple Team ID (ad-hoc signatures are rejected by `linkd` and `chronod`). The darwin module copies the Nix-built bundle to `/Applications/XDRBoost.app` and signs it inside-out using your local `Apple Development` certificate during activation.

## Local Development

```sh
make build      # Build with xcodebuild
make install    # Build, install to /Applications/XDRBoost.app, and launch
make metadata   # Re-extract Resources/Metadata.appintents after editing AppIntents
make project    # Regenerate XDRBoost.xcodeproj from project.yml (requires xcodegen)
```

Or run `nix build` to test the pure Nix package.

## CLI

```sh
xdr-boost --status
xdr-boost --on 3.0
xdr-boost --off
xdr-boost --toggle
xdr-boost --cycle
xdr-boost --settings
```
