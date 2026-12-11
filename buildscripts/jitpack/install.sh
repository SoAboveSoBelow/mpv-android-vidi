#!/bin/bash
# AM (THE_MPV_FORK_IS_A_PINNED_RELEASE) -->
# Run by JitPack for a requested tag. Installs that tag's released AAR into the
# local Maven repository under JitPack's coordinates, with a POM declaring the
# library's own dependencies.
#
# The dependencies are read from lib/build.gradle.kts at the same tag rather
# than written out here, so the POM cannot drift from what the library was
# built with. JitPack provides GROUP (com.github.<owner>), ARTIFACT (the repo)
# and VERSION (the tag).
# <-- AM (THE_MPV_FORK_IS_A_PINNED_RELEASE)
set -euo pipefail

: "${GROUP:?}" "${ARTIFACT:?}" "${VERSION:?}"
owner=${GROUP#com.github.}
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
work=$(mktemp -d)

aar="$work/$ARTIFACT-$VERSION.aar"
wget -q -O "$aar" \
	"https://github.com/$owner/$ARTIFACT/releases/download/$VERSION/$ARTIFACT-$VERSION.aar"

dependencies=""
while read -r coordinate; do
	IFS=: read -r group artifact version <<<"$coordinate"
	dependencies+="
    <dependency>
      <groupId>$group</groupId>
      <artifactId>$artifact</artifactId>
      <version>$version</version>
      <scope>runtime</scope>
    </dependency>"
done < <(grep -oP '^\s*implementation\("\K[^":]+:[^":]+:[^"]+(?="\))' "$root/lib/build.gradle.kts")

cat >"$work/pom.xml" <<POM
<?xml version="1.0" encoding="UTF-8"?>
<project xmlns="http://maven.apache.org/POM/4.0.0">
  <modelVersion>4.0.0</modelVersion>
  <groupId>$GROUP</groupId>
  <artifactId>$ARTIFACT</artifactId>
  <version>$VERSION</version>
  <packaging>aar</packaging>
  <dependencies>$dependencies
  </dependencies>
</project>
POM

mvn -B -q install:install-file -Dfile="$aar" -DpomFile="$work/pom.xml"
