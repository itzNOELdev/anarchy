#!/bin/bash
# Lays system_files/ over the image: shared/, then the folder of each part the
# image has.
source /ctx/common.sh

cp -a /ctx/system_files/shared/. /
for part in nvidia dx gx; do
  if has "$part"; then
    cp -a "/ctx/system_files/$part/." /
  fi
done

# Every pull checks what this file says, those of bootc included, and by itself
# it accepts anything from anywhere. Reynard's images have to be signed with the
# key the release signs them with; registries.d/reynard.yaml says where the
# signatures are. Fedora's file is added to, as a second one would replace it.
install -Dm644 /ctx/src/cosign.pub /usr/share/pki/containers/reynard.pub
policy=/usr/share/containers/policy.json
staged_policy=$(mktemp)
jq '.transports.docker["ghcr.io/reynard-linux"] = [{
  type: "sigstoreSigned",
  keyPath: "/usr/share/pki/containers/reynard.pub",
  signedIdentity: {type: "matchRepository"}
}]' "$policy" >"$staged_policy"
install -m644 "$staged_policy" "$policy"
rm -f "$staged_policy"
