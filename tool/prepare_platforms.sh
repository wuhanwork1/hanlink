#!/usr/bin/env bash
# HanLink platform generator & patcher for macOS / Linux (uses built-in perl)
# Usage:
#   bash ./tool/prepare_platforms.sh
#   bash ./tool/prepare_platforms.sh --platforms android,macos
#   bash ./tool/prepare_platforms.sh --skip-create

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
PLATFORMS="android,windows,macos"
SKIP_CREATE=0
SKIP_PUB_GET=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --platforms) PLATFORMS="$2"; shift 2 ;;
    --skip-create) SKIP_CREATE=1; shift ;;
    --skip-pub-get) SKIP_PUB_GET=1; shift ;;
    *) echo "Unknown argument: $1" >&2; exit 1 ;;
  esac
done

patch_platforms() {
  local root="$1"
  local kt_src="$root/tool/platform_templates/MainActivity.kt"
  [[ -f "$kt_src" ]] || { echo "Missing Kotlin template: $kt_src" >&2; exit 1; }

  if [[ -d "$root/android" ]]; then
    local kt_dst="$root/android/app/src/main/kotlin/io/hanlink/hanlink/MainActivity.kt"
    mkdir -p "$(dirname "$kt_dst")"
    find "$root/android/app/src/main" -name 'MainActivity.kt' -type f \
      ! -path "*/io/hanlink/hanlink/MainActivity.kt" -delete 2>/dev/null || true
    cp "$kt_src" "$kt_dst"

    local manifest="$root/android/app/src/main/AndroidManifest.xml"
    if [[ -f "$manifest" ]]; then
      perl -0pi -e '
        sub ensure_perm {
          my ($xml, $perm) = @_;
          return $xml if index($xml, "android:name=\"$perm\"") >= 0;
          $xml =~ s{(<manifest\b[^>]*>)}{$1\n    <uses-permission android:name="$perm" />};
          return $xml;
        }
        $_ = ensure_perm($_, "android.permission.INTERNET");
        $_ = ensure_perm($_, "android.permission.ACCESS_NETWORK_STATE");

        sub set_app_attr {
          my ($xml, $key, $val) = @_;
          $xml =~ s{(<application\b[^>]*>)}{
            my $tag = $1;
            if ($tag =~ /\Q$key\E="[^"]*"/) {
              $tag =~ s{\Q$key\E="[^"]*"}{$key="$val"};
            } else {
              my $ins = substr($tag, -2) eq "/>" ? -2 : -1;
              substr($tag, $ins, 0) = " " . $key . "=\"" . $val . "\"";
            }
            $tag;
          }e;
          return $xml;
        }
        $_ = set_app_attr($_, "android:label", "HanLink");
        $_ = set_app_attr($_, "android:usesCleartextTraffic", "true");

        if (index($_, "<queries>") < 0) {
          my $q = <<"EOF_Q";
    <queries>
        <package android:name="com.carriez.flutter_hbb" />
        <package android:name="com.tailscale.ipn" />
        <intent>
            <action android:name="android.intent.action.VIEW" />
            <data android:scheme="rustdesk" />
        </intent>
        <intent>
            <action android:name="android.intent.action.VIEW" />
            <data android:scheme="https" />
        </intent>
    </queries>

EOF_Q
          s{</manifest>}{$q</manifest>};
        }
      ' "$manifest"
    fi
  fi

  if [[ -d "$root/windows" ]]; then
    [[ -f "$root/windows/runner/main.cpp" ]] && \
      perl -pi -e 's/L"hanlink"/L"HanLink"/g' "$root/windows/runner/main.cpp"
    [[ -f "$root/windows/CMakeLists.txt" ]] && \
      perl -pi -e 's/set\(BINARY_NAME\s+"hanlink"\)/set(BINARY_NAME "HanLink")/' "$root/windows/CMakeLists.txt"
  fi

  if [[ -d "$root/macos" ]]; then
    local xc="$root/macos/Runner/Configs/AppInfo.xcconfig"
    [[ -f "$xc" ]] && perl -pi -e 's/^PRODUCT_NAME\s*=.*$/PRODUCT_NAME = HanLink/m' "$xc"

    for ent in "$root/macos/Runner/DebugProfile.entitlements" "$root/macos/Runner/Release.entitlements"; do
      if [[ -f "$ent" ]]; then
        perl -0pi -e '
          s{(<key>com\.apple\.security\.app-sandbox</key>\s*)<true\s*/>}{$1<false/>}g;
          if (index($_, "com.apple.security.network.client") < 0) {
            s{</dict>}{\n\t<key>com.apple.security.network.client</key>\n\t<true/>\n</dict>};
          }
        ' "$ent"
      fi
    done

    local info_plist="$root/macos/Runner/Info.plist"
    if [[ -f "$info_plist" ]]; then
      perl -0pi -e '
        if (index($_, "NSAppTransportSecurity") < 0) {
          my $ats = <<"EOF_ATS";
\t<key>NSAppTransportSecurity</key>
\t<dict>
\t\t<key>NSAllowsArbitraryLoads</key>
\t\t<true/>
\t\t<key>NSAllowsLocalNetworking</key>
\t\t<true/>
\t</dict>

EOF_ATS
          my $pos = rindex($_, "</dict>");
          substr($_, $pos, 0) = $ats if $pos >= 0;
        }
      ' "$info_plist"
    fi
  fi
}

if [[ "$SKIP_CREATE" -eq 0 ]]; then
  if ! command -v flutter >/dev/null 2>&1; then
    echo "flutter command not found in PATH." >&2
    exit 1
  fi
  TMP_DIR="$(mktemp -d)"
  trap 'rm -rf "$TMP_DIR"' EXIT

  echo "Running flutter create in temp dir..."
  (cd "$TMP_DIR" && flutter create --project-name hanlink --org io.hanlink \
    --platforms "$PLATFORMS" --no-pub "$TMP_DIR")

  IFS=',' read -ra PS <<< "$PLATFORMS"
  for raw in "${PS[@]}"; do
    p="$(echo "$raw" | tr -d '[:space:]')"
    [[ -z "$p" ]] && continue
    case "$p" in
      android|windows|macos|linux|ios|web) ;;
      *) continue ;;
    esac
    if [[ -d "$TMP_DIR/$p" ]]; then
      DST="$ROOT_DIR/$p"
      [[ "$DST" == "$ROOT_DIR/"* ]] || { echo "Unsafe path $DST" >&2; exit 1; }
      rm -rf "$DST"
      cp -R "$TMP_DIR/$p" "$DST"
      echo "Updated platform folder: $p"
    fi
  done
fi

patch_platforms "$ROOT_DIR"
echo "HanLink platform patches applied."

if [[ "$SKIP_PUB_GET" -eq 0 ]] && command -v flutter >/dev/null 2>&1; then
  (cd "$ROOT_DIR" && flutter pub get)
fi
