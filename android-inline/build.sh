#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# Run on a fresh Ubuntu x64 runner with Java 17, Flutter 3.47.7 and Android SDK.
set -euo pipefail
base=$(cd -- "$(dirname -- "$0")" && pwd -P)
out=$PWD/dist
[[ $(uname -sm) == 'Linux x86_64' ]] || { echo 'Linux x86_64 required' >&2; exit 1; }
[[ ! -e $out ]] || { echo 'dist already exists; use a fresh directory' >&2; exit 1; }
: "${ANDROID_HOME:?}" "${FLUTTER_ROOT:?}"
export TZ=Asia/Shanghai DSH_MAVEN_MIRRORS=0 XZ_THREADS=2
export DSH_TEST_FONT_DIR=${DSH_TEST_FONT_DIR:-/usr/share/fonts/opentype/noto}
export GRADLE_OPTS='-Dorg.gradle.daemon=false -Dorg.gradle.vfs.watch=false -Dorg.gradle.workers.max=2'
export ANDROID_NDK_HOME="$ANDROID_HOME/ndk/28.2.13676358"
export PATH="$ANDROID_HOME/build-tools/36.0.0:$PATH"

work=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/inline.XXXXXXXX")
echo "Build directory: $work"
bash "$base/prepare.sh" "$work/upstream"
cd "$work/upstream"
if [[ ${GITHUB_ACTIONS:-} == true ]]; then
  sudo apt-get update -qq
  sudo apt-get install -y --no-install-recommends fonts-noto-cjk fonts-noto-cjk-extra xz-utils zstd
  "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" --install \
    'platforms;android-36' 'build-tools;36.0.0' 'ndk;28.2.13676358'
fi
printf 'sdk.dir=%s\nflutter.sdk=%s\n' "$ANDROID_HOME" "$FLUTTER_ROOT" > app/android/local.properties
# The hosted runner is closer to the official distribution than to the mirror.
python3 - <<'PY'
from pathlib import Path
p = Path('app/android/gradle/wrapper/gradle-wrapper.properties')
p.write_text(p.read_text().replace('mirrors.cloud.tencent.com/gradle/gradle-9.3.1-all.zip',
                                  'services.gradle.org/distributions/gradle-9.3.1-bin.zip'))
PY
(
  cd app
  flutter precache --android
  flutter pub get --enforce-lockfile
  flutter gen-l10n
  dart analyze lib/ui/chat/inline_prompt.dart lib/ui/chat/chat_screen.dart lib/ui/chat/composer.dart \
    lib/plugins/native/native_state.dart test/chat/composer_inline_prompt_test.dart
  flutter test --no-pub --concurrency=1 test/chat/composer_inline_prompt_test.dart \
    test/chat/composer_keyboard_test.dart test/chat/composer_rebuild_test.dart
)
bash runtime/build-runtime.sh arm64-v8a
python3 -I tooling/check_runtime_bundle.py arm64
test ! -e app/android/key.properties
bash tooling/build-apk.sh --side --no-companion -f arm64
apk=app/build/app/outputs/flutter-apk/app-arm64-release.apk
badge=$(aapt2 dump badging "$apk")
[[ $badge == *"package: name='io.github.ccch1mneyyy.dsh_app.test'"* ]] || {
  echo 'Unexpected APK package; refusing to export.' >&2; exit 1;
}
apksigner verify "$apk"
mkdir "$out"
cp "$apk" "$out/inline-arm64-test.apk"
git rev-parse HEAD > "$out/upstream.txt"
(cd "$out" && sha256sum inline-arm64-test.apk | tee SHA256SUMS.txt)
