#!/usr/bin/env bash

# Script to generate cpanfile.snapshot for reproducible Perl builds
# Uses cpm for fast installation and Carton::Snapshot only to write the
# snapshot (cpm can consume cpanfile.snapshot via --snapshot / --resolver
# snapshot, but cannot create it; running `carton install` would reinstall
# everything with cpanm, which is much slower)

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
    echo "🥫 Now writing the snapshot from cpm's installed distribution metadata..."

    # Create a temporary container to write the snapshot with Carton::Snapshot
    # from the metadata cpm wrote under /tmp/local/lib/perl5/$archname/.meta.
    # This avoids `carton install`, which would reinstall the whole dependency
    # graph with cpanm (slow). We use docker cp to extract the snapshot because
    # container stdout would otherwise be mixed with the snapshot file.
    # cpm has --snapshot / --resolver snapshot for reading, but no writer - see
    # skaji/cpm#174.
    CONTAINER_ID=$(docker create "$BUILD_IMAGE" perl -e '
        use Carton::Snapshot;
        use Carton::CPANfile;
        my $cpanfile = Carton::CPANfile->new(path => "/tmp/cpanfile");
        $cpanfile->load;
        my $snapshot = Carton::Snapshot->new(path => "/tmp/cpanfile.snapshot");
        $snapshot->find_installs("/tmp/local", $cpanfile->requirements);
        $snapshot->save;
    ')

    echo "🥫 Running Carton::Snapshot to write cpanfile.snapshot in container $CONTAINER_ID..."
    # Start detached and wait: attaching with `docker start -a` can fail with
    # "error waiting for container: unexpected EOF" on long-running containers
    # even though the container keeps running and finishes successfully.
    docker start "$CONTAINER_ID" > /dev/null
    CONTAINER_EXIT_CODE="$(docker wait "$CONTAINER_ID")"
    if [[ "$CONTAINER_EXIT_CODE" != "0" ]]; then
        echo "ERROR: Snapshot generation failed inside the container (exit code $CONTAINER_EXIT_CODE)" >&2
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
