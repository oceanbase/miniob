#!/usr/bin/env bash
set -euo pipefail

source_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
work_dir=$(mktemp -d "$PWD/asan-configure.XXXXXX")
trap 'rm -rf -- "$work_dir"' EXIT

# Simulate a missing runtime only when the compiler links with ASan enabled.
cat > "$work_dir/compiler" <<'EOF'
compiler=$1
shift
asan=false
for arg in "$@"; do
    case "$arg" in
        -c|-E|-S) exec "$compiler" "$@" ;;
        -fsanitize=address) asan=true ;;
    esac
done
if "$asan"; then
    exec "$compiler" "$@" -Wl,-lminiob_test_missing_asan_runtime
fi
exec "$compiler" "$@"
EOF

mkdir "$work_dir/build"
compiler="$(command -v bash);$work_dir/compiler"
if (cd "$work_dir/build" && "$1" "$source_dir" -DENABLE_ASAN=ON \
        "-DCMAKE_C_COMPILER=$compiler;$2" "-DCMAKE_CXX_COMPILER=$compiler;$3") > "$work_dir/output" 2>&1; then
    echo "Expected configuration to fail with a missing ASan runtime" >&2
    exit 1
fi

if ! grep -Fq 'AddressSanitizer is unavailable' "$work_dir/output" ||
        ! grep -Fq -- '-DENABLE_ASAN=OFF' "$work_dir/output" ||
        grep -Fq 'Could NOT find Threads' "$work_dir/output"; then
    cat "$work_dir/output" >&2
    exit 1
fi
