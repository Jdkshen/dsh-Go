#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# Overlay a clean upstream tree, never this fork's older app/ directory.
set -euo pipefail
patch_dir=$(cd -- "$(dirname -- "$0")" && pwd -P)
upstream=8d197d8a9f0f77bdcaf953cc5c05e514425a1032
src=${1:?Usage: bash android-inline/prepare.sh PATH_TO_NEW_OR_CLEAN_UPSTREAM_CHECKOUT}

if [[ ! -e $src ]]; then
  git init --quiet -- "$src"
  git -C "$src" fetch --depth=1 --no-tags https://github.com/ccch1mneyyy/dsh-Go.git "$upstream"
  git -C "$src" checkout --quiet --detach FETCH_HEAD
fi
cd -- "$src"
[[ $(git rev-parse HEAD) == "$upstream" && -z $(git rev-parse --show-prefix) ]] || {
  echo "Expected a checkout of ccch1mneyyy/dsh-Go@$upstream" >&2; exit 1;
}
git diff --quiet HEAD -- app/lib/ui/chat app/lib/plugins/native app/test/chat \
  runtime/build-runtime.sh runtime/tests/test_runtime_fetch.py THIRD_PARTY_NOTICES.md || {
  echo 'Existing changes in files used by the overlay; stopping.' >&2; exit 1;
}
for file in app/lib/ui/chat/inline_prompt.dart app/test/chat/composer_inline_prompt_test.dart; do
  [[ ! -e $file && ! -L $file ]] || { echo "Refusing to replace $file" >&2; exit 1; }
done
# Termux removed the pinned .105 packages. Update the binaries and matching GPL source together.
patches=("$patch_dir/composer.patch" "$patch_dir/proot.patch")
git apply --whitespace=error --check "${patches[@]}"
git apply --whitespace=error "${patches[@]}"
install -Dm 644 "$patch_dir/inline_prompt.dart" app/lib/ui/chat/inline_prompt.dart
install -Dm 644 "$patch_dir/composer_inline_prompt_test.dart" app/test/chat/composer_inline_prompt_test.dart
git diff --check
printf 'Inline prompts applied to %s\n' "$upstream"
