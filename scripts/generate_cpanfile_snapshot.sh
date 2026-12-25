#!/usr/bin/env bash

# Script to generate cpanfile.snapshot for reproducible Perl builds
# Uses cpm for fast installation and Carton only for snapshot generation
# (cpm can consume cpanfile.snapshot via --snapshot / --resolver snapshot
#  using Carton::Snapshot, but cannot create it)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
SNAPSHOT_FILE="$REPO_ROOT/cpanfile.snapshot"
BACKUP_FILE="$REPO_ROOT/cpanfile.snapshot.backup"
BUILD_IMAGE="off-snapshot-builder"
CONTAINER_ID=""
HAD_SNAPSHOT=0
GENERATION_STARTED=0
GENERATION_SUCCEEDED=0

cleanup() {
    local status=$?
    if [[ "$GENERATION_SUCCEEDED" != "1" ]]; then
        if [[ "$HAD_SNAPSHOT" == "1" && -f "$BACKUP_FILE" ]]; then
            mv -f "$BACKUP_FILE" "$SNAPSHOT_FILE"
            echo "🥫 Restored backup snapshot"
        elif [[ "$GENERATION_STARTED" == "1" && "$HAD_SNAPSHOT" == "0" && -f "$SNAPSHOT_FILE" ]]; then
            rm -f "$SNAPSHOT_FILE"
        fi
    fi
    if [[ -n "$CONTAINER_ID" ]]; then
        docker rm -f "$CONTAINER_ID" > /dev/null 2>&1 || true
    fi
    docker rmi "$BUILD_IMAGE" > /dev/null 2>&1 || true
    return "$status"
}
trap cleanup EXIT

echo "🥫 Generating cpanfile.snapshot for reproducible Perl builds..."
echo "🥫 This may take 15-30 minutes depending on your system and network speed."
echo ""

# Check if Docker is available
if ! command -v docker &> /dev/null; then
    echo "ERROR: Docker is not installed or not in PATH" >&2
    exit 1
fi

# Change to repository root
cd "$REPO_ROOT"

# Clean up any existing snapshot to force regeneration
if [[ -f "$SNAPSHOT_FILE" ]]; then
    echo "🥫 Backing up existing cpanfile.snapshot..."
    mv -f "$SNAPSHOT_FILE" "$BACKUP_FILE"
    HAD_SNAPSHOT=1
    echo "🥫 Backup saved as cpanfile.snapshot.backup"
fi
GENERATION_STARTED=1

echo "🥫 Building Docker image (builder stage only)..."
echo "🥫 This will install all dependencies (including development deps) via cpm..."

# Build the builder stage without a snapshot
# This forces cpm to resolve from cpanfile (cpm auto-loads cpanfile.snapshot
# only when it exists and no explicit ARGV is given)
if docker build --target builder --build-arg CPANMOPTS=--with-develop -t "$BUILD_IMAGE" . ; then
    echo ""
    echo "🥫 Build successful!"
    echo "🥫 Now generating the snapshot using Carton..."

    # Create a temporary container to run Carton and extract the snapshot
    # We need to use docker cp because carton install outputs logs to stdout
    # which would contaminate the snapshot file if we used stdout redirection
    # cpm is used for installation; Carton is only used here to *generate*
    # the snapshot (cpm has --snapshot / --resolver snapshot for reading,
    # but no writer - see skaji/cpm#174).
    CONTAINER_ID=$(docker create "$BUILD_IMAGE" bash -c "
        export PERL_CARTON_PATH=/tmp/local
        cd /tmp
        carton install
    ")

    echo "🥫 Running Carton to generate snapshot in container $CONTAINER_ID..."
    # Start detached and wait: attaching with `docker start -a` can fail with
    # "error waiting for container: unexpected EOF" on long-running containers
    # even though the container keeps running and finishes successfully.
    docker start "$CONTAINER_ID" > /dev/null
    CONTAINER_EXIT_CODE="$(docker wait "$CONTAINER_ID")"
    if [[ "$CONTAINER_EXIT_CODE" != "0" ]]; then
        echo "ERROR: Carton failed inside the container (exit code $CONTAINER_EXIT_CODE)" >&2
        docker logs "$CONTAINER_ID" >&2 || true
        exit 1
    fi

    echo "🥫 Extracting cpanfile.snapshot from container..."
    docker cp "$CONTAINER_ID:/tmp/cpanfile.snapshot" "$SNAPSHOT_FILE"

    # Clean up the container
    docker rm -f "$CONTAINER_ID" > /dev/null 2>&1
    CONTAINER_ID=""

    if [[ -f "$SNAPSHOT_FILE" && -s "$SNAPSHOT_FILE" ]]; then
        echo "🥫 Successfully generated cpanfile.snapshot!"
        echo "🥫 Snapshot size: $(du -h "$SNAPSHOT_FILE" | cut -f1)"
        echo "🥫 Number of distributions: $(grep -c '^  [^ ]' "$SNAPSHOT_FILE" || true)"
        echo ""
        echo "🥫 Next steps:"
        echo "   1. Review the generated cpanfile.snapshot"
        echo "   2. Test the build: make build"
        echo "   3. Run tests: make tests"
        echo "   4. Commit the snapshot: git add cpanfile.snapshot && git commit -m 'chore: update cpanfile.snapshot'"

        # Remove backup if generation was successful
        if [[ "$HAD_SNAPSHOT" == "1" && -f "$BACKUP_FILE" ]]; then
            rm -f "$BACKUP_FILE"
            echo "🥫 Removed backup file"
        fi

        GENERATION_SUCCEEDED=1
        exit 0
    else
        echo "ERROR: cpanfile.snapshot was not created or is empty" >&2
        exit 1
    fi
else
    echo ""
    echo "ERROR: Docker build failed" >&2
    echo "🥫 Check the error messages above for details" >&2
    echo "🥫 Common issues:"
    echo "   - Network connectivity problems"
    echo "   - Insufficient disk space"
    echo "   - Dependency conflicts in cpanfile"
    exit 1
fi
