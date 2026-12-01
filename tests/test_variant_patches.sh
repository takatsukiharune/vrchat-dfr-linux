#!/usr/bin/env bash
# apply_variant_patches and checkout_dxvk from scripts/lib.sh, on a local
# repository with a submodule, as GE-Proton11-15 patches subprojects/dxbc-spirv.
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$repo_dir/scripts/lib.sh"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0=protocol.file.allow GIT_CONFIG_VALUE_0=always
export GIT_CONFIG_KEY_1=init.defaultBranch GIT_CONFIG_VALUE_1=main
fail() { echo "FAIL: $*" >&2; exit 1; }

git init -q "$scratch/sub"
echo one > "$scratch/sub/file.txt"
git -C "$scratch/sub" add file.txt && git -C "$scratch/sub" commit -q -m sub
git init -q "$scratch/dxvk"
cd "$scratch/dxvk"
echo top > top.txt
git submodule -q add "$scratch/sub" subprojects/sub 2>/dev/null
git add -A && git commit -q -m base && git tag -a -m v1.0 v1.0
base="$(git rev-parse HEAD)"

mkdir "$scratch/variant"
cat > "$scratch/variant/01.patch" <<'EOF'
--- a/subprojects/sub/file.txt
+++ b/subprojects/sub/file.txt
@@ -1 +1 @@
-one
+two
EOF

apply_variant_patches "$scratch/variant" GE-Test
[[ "$(cat subprojects/sub/file.txt)" == two ]] || fail "patch not applied"
[[ -z "$(git status --porcelain)" ]] || fail "submodule change left uncommitted: $(git status --porcelain)"
[[ "$(git describe --dirty=+)" != *+ ]] || fail "describe marks the tree dirty"
[[ "$(git rev-parse HEAD:subprojects/sub)" != "$(git rev-parse "$base:subprojects/sub")" ]] \
  || fail "the commit does not record the submodule change"

# Back to the base: the submodule loses the change, so the patch applies again.
echo stray > subprojects/sub/untracked.txt
checkout_dxvk "$base"
[[ "$(cat subprojects/sub/file.txt)" == one ]] || fail "checkout_dxvk kept the submodule change"
[[ ! -e subprojects/sub/untracked.txt ]] || fail "checkout_dxvk kept an untracked file in the submodule"
apply_variant_patches "$scratch/variant" GE-Test || fail "patch does not apply a second time"

# build-dxvk.sh names the base with --long, so a tagged base still names its commit.
[[ "$(git describe --long "$base")" =~ ^v1\.0-0-g[0-9a-f]{7,}$ ]] || fail "describe --long: $(git describe --long "$base")"
echo "variant patches: ok"
