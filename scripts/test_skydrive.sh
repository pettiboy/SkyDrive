#!/bin/bash
# Offline after the Mac and Android builds. Uses temporary test identities only.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
xcrun clang++ -std=c++20 -fobjc-arc -framework AppKit -framework CoreGraphics \
  apps/desktop/tests/macos_permission_guide_test.mm -o "$work/permission-guide"
"$work/permission-guide"
echo "PASS: Mac permission guide layout, drag payload and dismissal"
zxing=$(find "$HOME/.gradle/caches/modules-2/files-2.1/com.google.zxing/core/3.5.4" -name '*.jar' | head -1)
json=$(find apps/android/.native/packages/n/nlohmann_json -path '*/include/nlohmann/json.hpp' | head -1)
crypto_root="${OPENSSL_PREFIX:-$(brew --prefix openssl@3)}"
clang++ -std=c++20 -I. -Iapps/desktop/src -Iapps/desktop/src/common -Iapps/desktop/src/gui \
  -Ilibs/controller/include -I"$crypto_root/include" -I"${json%/nlohmann/json.hpp}" \
  apps/desktop/tests/skydrive_pairing.mm libs/controller/src/mobile_device_trust.cpp \
  apps/desktop/src/gui/runtime/{trusted_devices,device_identity_store}.cpp \
  apps/desktop/src/common/private_file.cpp -L"$crypto_root/lib" -lcrypto \
  -framework CoreImage -framework Foundation -o "$work/roundtrip"
"$work/roundtrip" "$work"
"$JAVA_HOME/bin/javac" -cp "$zxing" -d "$work" apps/android/test/PairingCodeTest.java \
  apps/android/app/src/main/java/cn/crossdesk/mobile/PairingCode.java
"$JAVA_HOME/bin/java" -ea -cp "$work:$zxing" cn.crossdesk.mobile.PairingCodeTest "$work"
xcrun swiftc apps/ios/CrossDeskMobile/SkyDrivePair.swift apps/ios/tests/SkyDrivePairTest.swift -o "$work/swift-test"
"$work/swift-test" "$work/expected.txt"
