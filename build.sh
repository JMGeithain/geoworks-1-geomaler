#!/bin/sh
# Baut GEOMALER.GEO mit dem SDK pcgeos-1-sdk-v2
# (https://github.com/dnesbitt142/pcgeos-1-sdk-v2). Aufruf:
#   SDK=/pfad/zu/pcgeos-1-sdk-v2 ./build.sh
# Ergebnis: out/GEOMALER.GEO (-> GEOWORKS\WORLD)
set -e
cd "$(dirname "$0")"
HERE=$(pwd)
SDK=${SDK:-$HERE/../pcgeos-1-sdk-v2}
export SDK
python3 tools/gen_icons.py >/dev/null && python3 tools/gen_helptext.py 72 76 >/dev/null
(cd icon && python3 make_icon.py >/dev/null && python3 build_monikers.py >/dev/null)
(cd "$SDK" && perl sdk.pl build --project "$HERE/app" >/dev/null)
mkdir -p out
perl icon/postbuild.pl "$SDK/build/geomaler/geomaler.geo" out/GEOMALER.GEO icon 640 440
# Emulator-Test (braucht python3 mit unicorn und pillow)
if [ "$1" = "test" ]; then
  (cd test && nasm -f bin -I "$SDK/tools/ensemble12/" -I ../app/ -o g.bin wrap.nasm && python3 test_geomaler.py)
fi
