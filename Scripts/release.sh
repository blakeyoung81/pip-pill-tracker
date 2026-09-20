#!/bin/zsh
# Archive, export and upload Pip to App Store Connect.
# Recipe that works from a non-interactive shell on this Mac: archive UNSIGNED (one of the two
# development certificates blocks on a keychain prompt), then let -exportArchive sign for
# distribution with the App Store Connect API key.
set -u
cd "$(dirname "$0")/.."
# Credentials come from the environment so they aren't committed:
#   export ASC_KEY_ID=...; export ASC_ISSUER_ID=...
# The private key stays in ~/.appstoreconnect/private_keys/AuthKey_$ASC_KEY_ID.p8
KID="${ASC_KEY_ID:?set ASC_KEY_ID}"; ISS="${ASC_ISSUER_ID:?set ASC_ISSUER_ID}"
KEY="${ASC_KEY_PATH:-$HOME/.appstoreconnect/private_keys/AuthKey_$KID.p8}"
LOGS=build/release-logs; mkdir -p $LOGS
python3 Scripts/validate_catalog.py || { echo "catalog invalid; not releasing"; exit 1; }
rm -rf build/PillBuddy.xcarchive build/export
xcodebuild archive -project PillBuddy.xcodeproj -scheme PillBuddy -destination "generic/platform=iOS" \
  -archivePath build/PillBuddy.xcarchive -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" > $LOGS/archive.log 2>&1
echo "archive exit $?"; grep -E "ARCHIVE (SUCCEEDED|FAILED)| error:" $LOGS/archive.log | head -3
xcodebuild -exportArchive -archivePath build/PillBuddy.xcarchive -exportPath build/export -exportOptionsPlist Scripts/ExportOptions.plist \
  -allowProvisioningUpdates -authenticationKeyPath "$KEY" -authenticationKeyID $KID -authenticationKeyIssuerID $ISS > $LOGS/export.log 2>&1
echo "export exit $?"; grep -E "EXPORT (SUCCEEDED|FAILED)| error:" $LOGS/export.log | head -3
ls -la build/export/PillBuddy.ipa || exit 1
unzip -p build/export/PillBuddy.ipa 'Payload/PillBuddy.app/Info.plist' | plutil -convert json -o - - | python3 -c "import sys,json; d=json.load(sys.stdin); print('bundle', d.get('CFBundleShortVersionString'), '(', d.get('CFBundleVersion'), ')', d.get('CFBundleDisplayName'), 'encryption:', d.get('ITSAppUsesNonExemptEncryption'))"
xcrun altool --upload-app -f build/export/PillBuddy.ipa -t ios --apiKey $KID --apiIssuer $ISS > $LOGS/upload.log 2>&1
echo "upload exit $?"; grep -iE "UPLOAD SUCCEEDED|error|Delivery UUID" $LOGS/upload.log | head -5
