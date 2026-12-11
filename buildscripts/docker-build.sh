#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

echo "building Docker image..."
docker build -t mpv-android-builder "$SCRIPT_DIR"

echo "starting the container..."
# forward all arguments
status=0
docker run --rm \
    -v "$PROJECT_DIR:/home/mpvbuilder/mpv-android" \
    --env-file <(cat <<EOF
JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
ANDROID_HOME=/opt/android-sdk
ANDROID_NDK_HOME=/opt/android-sdk/ndk-bundle
GIT_CONFIG_COUNT=1
GIT_CONFIG_KEY_0=safe.directory
GIT_CONFIG_VALUE_0=*
IN_CI=1
EOF
) \
    mpv-android-builder "$@" || status=$?

# AM (A_CONTAINER_OUTPUT_BELONGS_TO_THE_HOST_USER) -->
# The container runs as root, so everything it writes into the mounted
# project - deps/*/_build, prefix/, lib/src/main/libs, lib/build - is
# root-owned on the host. lib/ is not only this script's: the app that
# consumes this library includes it as a Gradle project, and the host's
# Gradle then cannot delete or replace what the container generated there
# (seen as ":lib:generateDebugBuildConfig - Unable to delete directory
# lib/build/generated/source/buildConfig/debug"). Ownership is handed back
# after every run, failed ones included, so the tree is never left half
# root-owned; the build's own exit status is what this script returns.
echo "returning build output to $(id -un)..."
docker run --rm --entrypoint chown \
    -v "$PROJECT_DIR:/home/mpvbuilder/mpv-android" \
    mpv-android-builder -R "$(id -u):$(id -g)" /home/mpvbuilder/mpv-android
#
# The other side of the same mismatch: the mounted tree belongs to the host
# user, not to the container's root, so git inside the container refuses it
# as "dubious ownership" - write_versions.sh's `git rev-parse` in
# deps/ffmpeg then returns nothing and the library reports an empty ffmpeg
# version. safe.directory, passed as environment config above, tells the
# container's git the mount is trusted.
#
# IN_CI=1: the image already carries every build tool, so download-sdk.sh must
# not try to apt-get them again - with no terminal to answer its prompt, a
# package it thought missing would abort the download.
# <-- AM (A_CONTAINER_OUTPUT_BELONGS_TO_THE_HOST_USER)

exit $status