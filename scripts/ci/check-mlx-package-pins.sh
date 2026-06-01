#!/usr/bin/env bash
set -euo pipefail

MLX_SWIFT_REPO="${MLX_SWIFT_REPO:-https://github.com/RNT56/mlx-swift}"
MLX_SWIFT_LM_REPO="${MLX_SWIFT_LM_REPO:-https://github.com/RNT56/mlx-swift-lm}"
MLX_SWIFT_MIN_REVISION="271597f767f37ce32c1ee07b94af06c14bf25761"
MLX_SWIFT_LM_MIN_REVISION="fdadfc9c9933b5701e11ab1d1b97557c67420493"
MLX_SWIFT_NESTED_MLX_REVISION="5267f0de3030682e9bf8d1145212a650138531a4"
MLX_SWIFT_NESTED_MLX_C_REVISION="14934a02649f3185ae97fcf8812beacc18046c7e"
PROJECT_FILE="Pines.xcodeproj/project.pbxproj"
XCODE_PACKAGE_RESOLVED="Pines.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
TURBOQUANT_DOC="docs/TURBOQUANT.md"
COMPATIBILITY_PAIR_JSON="docs/turboquant-implementation/compatibility-pair.json"
MLX_RUNTIME_BRIDGE="Pines/Runtime/MLXRuntimeBridge.swift"

OLD_MLX_SWIFT_REVISIONS=(
  "d47300f02ba98fb2ee4d5e48b286c4d129cb1ed4"
  "e31db29c5ad5dc4388283fe0288f5489ad85376d"
  "a90d4612cf4baa4e294bdaca180a817dd4766b86"
  "f953ffa250d3c6625b263cc009a648f758d8d189"
  "e2ea10cd7febaa13ca7d7ff5fb2329e912e6ae77"
  "7ff42964f0e3bdb700c071f66faa865bde6abfae"
  "cd634260267dcd8e691bcb2ef9088c2050ca1f99"
  "36e579115ae9c9d254f93b2be646efa37fccfb34"
  "171c2c035a16a1ecbbae4bae95e23240044da5db"
  "08be729119bf830c321b2df372542c4cf60e2ab8"
  "38394a315e2503a50814968b691e6f24214b197d"
  "2064810c5b9b11b5dfdaf1a94ebff940d18fa649"
  "cbbfa6d82100ebc0dfbf29c91586adfeb0e6e37b"
)
OLD_MLX_SWIFT_LM_REVISIONS=(
  "21eea68cb435bc5cfc16e2992984cc750646f87d"
  "3bff28010e182019ab3d889c612c423aa483039d"
  "18c8c8a37c1c1f87a77a3b4a0059406187675dbf"
  "87ff1bd48747d256ee3b2abe972c86618c993031"
  "9bc0c9daff4b3c2103264148e3f963386732d447"
  "9700d15dfaca8e0cbbea5e0b62ef22a92d057c99"
  "4c97506a60d790ec6a514fd453f42186a7f5c9c9"
  "8f6d6bd7254d5e82cf5da79d85640285fab8609f"
  "4faaaa5968c23c324b4a267b2af050767a4fcdd1"
  "76c5db10de2f974dd148ab17c3b7cfa9b8264ad0"
  "aa6d184d009c789a06a8eb51c4ca6c93b473204e"
  "05b75f3f11952031c71d804eddceed8c8abbbcb7"
  "4dc1058c736e01173a51ac0e52520ff1aa196e50"
  "c8bcdf0f1f90e7f2c02c204bda7c5395a40a8ddb"
  "3fb0a48df5688615e6f948e0cffc93acf1266d86"
  "841faadf8b38408ed79de8a336be3eb7dcce8382"
  "cb8726f991a6e6e9eeadc60b34d65b14d2c4a1c9"
  "0764dd77ef0e349dcdf86f4c2deffe439a4df137"
  "7227cdbe1b034d4a352baf870edcc566411e1819"
  "f0c4eddd8da089695e018ac9eca4eea1895982e6"
  "839fc38af6fcc54573e654295fe28e867bfd31ba"
  "66425379c0b6872f1aea68288a382e08e9470686"
  "02d671a82dbe8d6591ace67f46705b7aa77209eb"
  "b28ada431ae3bacd5ae3bea191b52bc53f0fbad0"
)

fail() {
  echo "$1" >&2
  exit 1
}

is_sha() {
  [[ "$1" =~ ^[0-9a-f]{40}$ ]]
}

project_yml_revision() {
  local package="$1"
  awk -v package="$package" '
    $1 == package ":" { in_package = 1; next }
    in_package && $1 == "revision:" { print $2; exit }
    in_package && $0 ~ /^  [[:alnum:]_]+:/ { exit }
  ' project.yml
}

pbxproj_revision() {
  local repository="$1"
  awk -v repository="$repository" '
    index($0, "/* XCRemoteSwiftPackageReference \"" repository "\" */ = {") { in_package = 1; next }
    in_package && $1 == "revision" {
      value = $3
      gsub(/[;"]/, "", value)
      print value
      exit
    }
    in_package && $0 ~ /^\t\t};/ { exit }
  ' "$PROJECT_FILE"
}

package_resolved_revision() {
  local identity="$1"
  python3 - "$XCODE_PACKAGE_RESOLVED" "$identity" <<'PY'
import json
import sys

path, identity = sys.argv[1:]
with open(path, encoding="utf-8") as handle:
    data = json.load(handle)
for pin in data.get("pins", []):
    if pin.get("identity") == identity:
        print(pin.get("state", {}).get("revision", ""))
        break
PY
}

require_sha() {
  local name="$1"
  local value="$2"

  if ! is_sha "$value"; then
    fail "$name revision is missing or is not a 40-character lowercase SHA: $value"
  fi
}

require_absent() {
  local file="$1"
  local revision="$2"
  local message="$3"

  if grep -q "$revision" "$file"; then
    fail "$message"
  fi
}

verify_not_below_minimum() {
  local name="$1"
  local repo="$2"
  local revision="$3"
  local minimum="$4"

  if [[ "$revision" == "$minimum" ]]; then
    return 0
  fi

  local tmp_dir
  tmp_dir="$(mktemp -d)"
  git -C "$tmp_dir" init -q
  if ! git -C "$tmp_dir" fetch --quiet --filter=blob:none "$repo" "$minimum" "$revision"; then
    fail "Unable to fetch $name revisions from $repo for ancestry validation."
  fi
  if ! git -C "$tmp_dir" merge-base --is-ancestor "$minimum" "$revision"; then
    fail "$name revision $revision is below known-good minimum $minimum."
  fi
  rm -rf "$tmp_dir"
}

verify_nested_mlx_revisions() {
  local revision="$1"
  local tmp_dir
  tmp_dir="$(mktemp -d)"
  git -C "$tmp_dir" init -q
  if ! git -C "$tmp_dir" fetch --quiet --depth=1 "$MLX_SWIFT_REPO" "$revision"; then
    fail "Unable to fetch mlx-swift revision $revision to inspect nested mlx pin."
  fi

  local nested_revision
  nested_revision="$(
    git -C "$tmp_dir" ls-tree FETCH_HEAD:Source/Cmlx mlx |
      awk '$2 == "commit" && $4 == "mlx" { print $3 }'
  )"
  if [[ "$nested_revision" != "$MLX_SWIFT_NESTED_MLX_REVISION" ]]; then
    fail "mlx-swift revision $revision embeds mlx $nested_revision, expected $MLX_SWIFT_NESTED_MLX_REVISION."
  fi

  local nested_mlx_c_revision
  nested_mlx_c_revision="$(
    git -C "$tmp_dir" ls-tree FETCH_HEAD:Source/Cmlx mlx-c |
      awk '$2 == "commit" && $4 == "mlx-c" { print $3 }'
  )"
  if [[ "$nested_mlx_c_revision" != "$MLX_SWIFT_NESTED_MLX_C_REVISION" ]]; then
    fail "mlx-swift revision $revision embeds mlx-c $nested_mlx_c_revision, expected $MLX_SWIFT_NESTED_MLX_C_REVISION."
  fi
  rm -rf "$tmp_dir"
}

verify_compatibility_pair_policy() {
  local expected_pair_id="$1"

  python3 - "$COMPATIBILITY_PAIR_JSON" "$expected_pair_id" <<'PY'
import json
import sys

path, expected_pair_id = sys.argv[1:]
with open(path, encoding="utf-8") as handle:
    data = json.load(handle)

pair_id = data.get("compatibilityPairID")
promotion_pair_id = (data.get("productionPinPromotion") or {}).get("compatibilityPairID")
if pair_id != expected_pair_id or promotion_pair_id != expected_pair_id:
    raise SystemExit(
        f"{path} does not keep the authoritative compatibility pair ID synchronized with pins."
    )

claim_policy = data.get("claimPolicy") or {}
if claim_policy.get("pinsOnlyEvidenceLevel") != "unverified":
    raise SystemExit(f"{path} must keep pins-only evidence at Unverified.")
if claim_policy.get("verifiedOrCertifiedProductClaimsAllowed") is not False:
    raise SystemExit(f"{path} must not allow Verified/Certified product claims from pins.")
PY
}

echo "Checking MLX fork package pins..."

project_mlx_swift_revision="$(project_yml_revision MLXSwift)"
project_mlx_swift_lm_revision="$(project_yml_revision MLXSwiftLM)"
pbx_mlx_swift_revision="$(pbxproj_revision mlx-swift)"
pbx_mlx_swift_lm_revision="$(pbxproj_revision mlx-swift-lm)"
xcode_resolved_mlx_swift_revision="$(package_resolved_revision mlx-swift)"
xcode_resolved_mlx_swift_lm_revision="$(package_resolved_revision mlx-swift-lm)"

require_sha "project.yml mlx-swift" "$project_mlx_swift_revision"
require_sha "project.yml mlx-swift-lm" "$project_mlx_swift_lm_revision"
require_sha "Pines.xcodeproj mlx-swift" "$pbx_mlx_swift_revision"
require_sha "Pines.xcodeproj mlx-swift-lm" "$pbx_mlx_swift_lm_revision"
require_sha "Xcode Package.resolved mlx-swift" "$xcode_resolved_mlx_swift_revision"
require_sha "Xcode Package.resolved mlx-swift-lm" "$xcode_resolved_mlx_swift_lm_revision"

if [[ "$project_mlx_swift_revision" != "$pbx_mlx_swift_revision" ]]; then
  fail "project.yml and Pines.xcodeproj disagree for mlx-swift: $project_mlx_swift_revision vs $pbx_mlx_swift_revision."
fi
if [[ "$project_mlx_swift_lm_revision" != "$pbx_mlx_swift_lm_revision" ]]; then
  fail "project.yml and Pines.xcodeproj disagree for mlx-swift-lm: $project_mlx_swift_lm_revision vs $pbx_mlx_swift_lm_revision."
fi
if [[ "$project_mlx_swift_revision" != "$xcode_resolved_mlx_swift_revision" ]]; then
  fail "project.yml and Xcode Package.resolved disagree for mlx-swift: $project_mlx_swift_revision vs $xcode_resolved_mlx_swift_revision."
fi
if [[ "$project_mlx_swift_lm_revision" != "$xcode_resolved_mlx_swift_lm_revision" ]]; then
  fail "project.yml and Xcode Package.resolved disagree for mlx-swift-lm: $project_mlx_swift_lm_revision vs $xcode_resolved_mlx_swift_lm_revision."
fi

expected_pair_id="mlx-swift-${project_mlx_swift_revision}+mlx-swift-lm-${project_mlx_swift_lm_revision}"

for revision in "${OLD_MLX_SWIFT_REVISIONS[@]}"; do
  require_absent project.yml "$revision" "project.yml still references an obsolete mlx-swift revision."
  require_absent "$PROJECT_FILE" "$revision" "Generated Xcode project still references an obsolete mlx-swift revision."
  require_absent "$XCODE_PACKAGE_RESOLVED" "$revision" "Xcode Package.resolved still references an obsolete mlx-swift revision."
done
for revision in "${OLD_MLX_SWIFT_LM_REVISIONS[@]}"; do
  require_absent project.yml "$revision" "project.yml still references an obsolete mlx-swift-lm revision."
  require_absent "$PROJECT_FILE" "$revision" "Generated Xcode project still references an obsolete mlx-swift-lm revision."
  require_absent "$XCODE_PACKAGE_RESOLVED" "$revision" "Xcode Package.resolved still references an obsolete mlx-swift-lm revision."
done

if ! grep -q "$project_mlx_swift_revision" "$TURBOQUANT_DOC"; then
  fail "$TURBOQUANT_DOC does not document the pinned mlx-swift revision $project_mlx_swift_revision."
fi
if ! grep -q "$project_mlx_swift_lm_revision" "$TURBOQUANT_DOC"; then
  fail "$TURBOQUANT_DOC does not document the pinned mlx-swift-lm revision $project_mlx_swift_lm_revision."
fi
if ! grep -q "$project_mlx_swift_revision" "$COMPATIBILITY_PAIR_JSON"; then
  fail "$COMPATIBILITY_PAIR_JSON does not record the pinned mlx-swift revision $project_mlx_swift_revision."
fi
if ! grep -q "$project_mlx_swift_lm_revision" "$COMPATIBILITY_PAIR_JSON"; then
  fail "$COMPATIBILITY_PAIR_JSON does not record the pinned mlx-swift-lm revision $project_mlx_swift_lm_revision."
fi
if ! grep -q "$expected_pair_id" "$MLX_RUNTIME_BRIDGE"; then
  fail "$MLX_RUNTIME_BRIDGE does not expose the expected compatibility pair ID $expected_pair_id."
fi
verify_compatibility_pair_policy "$expected_pair_id"

verify_not_below_minimum "mlx-swift" "$MLX_SWIFT_REPO" "$project_mlx_swift_revision" "$MLX_SWIFT_MIN_REVISION"
verify_not_below_minimum "mlx-swift-lm" "$MLX_SWIFT_LM_REPO" "$project_mlx_swift_lm_revision" "$MLX_SWIFT_LM_MIN_REVISION"
verify_nested_mlx_revisions "$project_mlx_swift_revision"

echo "MLX fork package pins are aligned and at or above the known-good minimum revisions. Pin alignment is not Verified/Certified evidence."
