{ self }:
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.xdr-boost;
  user = config.system.primaryUser;

  appPath = "/Applications/XDRBoost.app";
  appExecutable = "${appPath}/Contents/MacOS/XDRBoost";
  appexPath = "${appPath}/Contents/PlugIns/XDRBoostWidget.appex";
in
{
  options.programs.xdr-boost = {
    enable = lib.mkEnableOption "XDR Boost, a headless HDR brightness daemon with macOS Control Center controls and widgets";

    package = lib.mkOption {
      type = lib.types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.xdr-boost;
      defaultText = lib.literalExpression "inputs.xdr-boost.packages.\${pkgs.stdenv.hostPlatform.system}.xdr-boost";
      description = "The xdr-boost package to install.";
    };

    autostart = lib.mkEnableOption "XDR Boost background daemon at login";

    signingIdentity = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "Apple Development: Jane Doe (XXXXXXXXXX)";
      description = ''
        Code signing identity (SHA-1 hash, common name, or substring) from the
        primary user's keychain used to sign XDRBoost.app and its WidgetKit
        extension. Resolved against valid code-signing identities so expired
        duplicates are ignored. When null, selects the first valid
        "Apple Development" identity automatically.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = pkgs.stdenv.hostPlatform.system == "aarch64-darwin";
        message = "XDR Boost supports Apple silicon Macs only.";
      }
    ];

    system.requiresPrimaryUser = [ "programs.xdr-boost" ];

    environment.systemPackages = [ cfg.package ];

    launchd.user.agents.xdr-boost = lib.mkIf cfg.autostart {
      serviceConfig = {
        ProgramArguments = [
          appExecutable
          "--background"
        ];
        RunAtLoad = true;
        KeepAlive = true;
        ProcessType = "Interactive";
      };
    };

    # macOS WidgetKit / ControlWidget extensions require a code signature with
    # a real Apple Team ID; ad-hoc signatures are rejected by linkd and chronod.
    # Copy the Nix-built bundle to /Applications and sign inside-out with the
    # user's Apple Development certificate during activation.
    system.activationScripts.postActivation.text = ''
      echo "installing and signing XDRBoost.app for ${user}..." >&2
      (
        set -euo pipefail
        uid=$(/usr/bin/id -u ${lib.escapeShellArg user})
        as_user() {
          /bin/launchctl asuser "$uid" \
            /usr/bin/sudo --user=${lib.escapeShellArg user} --set-home -- "$@"
        }

        ${
          if cfg.signingIdentity != null then
            ''
              wanted=${lib.escapeShellArg cfg.signingIdentity}
              identity=$(
                as_user /usr/bin/security find-identity -v -p codesigning 2>/dev/null \
                  | /usr/bin/awk -v q="$wanted" 'index($0, q) > 0 && /^[[:space:]]*[0-9]+\)/ { print $2; exit }'
              )
            ''
          else
            ''
              identity=$(
                as_user /usr/bin/security find-identity -v -p codesigning 2>/dev/null \
                  | /usr/bin/awk '/"Apple Development:/ { print $2; exit }'
              )
            ''
        }

        if [ -z "$identity" ]; then
          echo "warning: no valid Apple Development signing identity found for ${user}; skipping XDRBoost.app signing" >&2
          exit 0
        fi

        stamp_dir="/Users/${user}/Library/Caches"
        stamp_file="$stamp_dir/me.sandydoo.xdr-boost.stamp"
        desired_stamp="${cfg.package} $identity"

        if [ -d ${lib.escapeShellArg appPath} ] \
          && [ -f "$stamp_file" ] \
          && [ "$(/bin/cat "$stamp_file" 2>/dev/null)" = "$desired_stamp" ] \
          && /usr/bin/codesign --verify --deep --strict ${lib.escapeShellArg appPath} 2>/dev/null; then
          exit 0
        fi

        tmp_app="/Applications/.XDRBoost.app.tmp"
        /bin/rm -rf "$tmp_app"
        /bin/cp -R ${lib.escapeShellArg "${cfg.package}/share/xdr-boost/XDRBoost.app"} "$tmp_app"
        /bin/chmod -R u+w "$tmp_app"
        /usr/sbin/chown -R ${lib.escapeShellArg "${user}:admin"} "$tmp_app"

        as_user /usr/bin/codesign --force --sign "$identity" \
          --entitlements ${lib.escapeShellArg "${cfg.package}/share/xdr-boost/Widget.entitlements"} \
          "$tmp_app/Contents/PlugIns/XDRBoostWidget.appex"
        as_user /usr/bin/codesign --force --sign "$identity" "$tmp_app"

        /bin/rm -rf ${lib.escapeShellArg appPath}
        /bin/mv "$tmp_app" ${lib.escapeShellArg appPath}

        as_user /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f ${lib.escapeShellArg appPath} || true
        as_user /usr/bin/pluginkit -a ${lib.escapeShellArg appexPath} || true

        as_user /bin/mkdir -p "$stamp_dir"
        printf '%s\n' "$desired_stamp" > "$stamp_file"
        /usr/sbin/chown ${lib.escapeShellArg "${user}:staff"} "$stamp_file"

        ${lib.optionalString cfg.autostart ''
          /bin/launchctl kickstart -k "gui/$uid/org.nixos.xdr-boost" 2>/dev/null || true
        ''}
      ) || echo "warning: failed to install/sign XDRBoost.app" >&2
    '';
  };
}
