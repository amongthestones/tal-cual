#!/bin/zsh
# Builds for devices and runs the touch tests on both simulators, all at once.
cd ${0:a:h}; mkdir -p build
(xcodebuild -scheme TalCual -configuration Release -destination "generic/platform=iOS" -derivedDataPath build build > build/log.txt 2>&1; echo "device build exit $?"; grep "error:" build/log.txt | sort -u) &
(xcodebuild -scheme TalCual -destination "generic/platform=iOS Simulator" -derivedDataPath build/sim ARCHS=arm64 build-for-testing > build/log3.txt 2>&1 || { grep "error:" build/log3.txt | sort -u; exit 1; }
 for d in Vocal-iPhone Vocal-iPad; do
  (perl -e 'alarm 170; exec @ARGV' xcodebuild -scheme TalCual -destination "platform=iOS Simulator,name=$d" -derivedDataPath build/sim ARCHS=arm64 test-without-building > build/ui-$d.txt 2>&1
   echo "== $d"; grep -E "Test Case.*(passed|failed)|error:" build/ui-$d.txt || echo "TESTS DID NOT RUN") &
 done; wait) &
wait
