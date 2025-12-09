#!/usr/bin/env bash
# Test helper functions

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Test counters
TESTS_RUN=0
TESTS_PASSED=0
TESTS_FAILED=0

# Test results array
declare -a FAILED_TESTS=()

# Suite tracking
CURRENT_SUITE_NAME=""
export SUITE_RESULTS_DIR="/tmp/dbctl_test_results"

# MySQL helper using login path (avoids password warnings)
mysql_test() {
    # Use login path if available, otherwise fall back to credentials
    if mysql_config_editor print --login-path=dbctl_test &>/dev/null; then
        mysql --login-path=dbctl_test "$@" 2>/dev/null
    else
        mysql -h"${TEST_MYSQL_HOST:-127.0.0.1}" -P"${TEST_MYSQL_PORT:-33060}" -u"${TEST_MYSQL_USER:-root}" -p"${TEST_MYSQL_PASSWORD:-test_password}" "$@" 2>/dev/null
    fi
}

# Print colored output
print_color() {
    local color="$1"
    local msg="$2"
    echo -e "${color}${msg}${NC}"
}

info() {
    print_color "$BLUE" "[INFO] $1"
}

success() {
    print_color "$GREEN" "[PASS] $1"
}

error() {
    print_color "$RED" "[FAIL] $1"
}

warn() {
    print_color "$YELLOW" "[WARN] $1"
}

# Test assertion functions
assert_equals() {
    local expected="$1"
    local actual="$2"
    local msg="${3:-Assertion failed}"

    if [[ "$expected" == "$actual" ]]; then
        return 0
    else
        error "$msg (expected: '$expected', got: '$actual')"
        return 1
    fi
}

assert_not_equals() {
    local not_expected="$1"
    local actual="$2"
    local msg="${3:-Values should not be equal}"

    if [[ "$not_expected" != "$actual" ]]; then
        return 0
    else
        error "$msg (both values: '$actual')"
        return 1
    fi
}

assert_file_exists() {
    local file="$1"
    local msg="${2:-File should exist: $file}"

    if [[ -f "$file" ]]; then
        return 0
    else
        error "$msg"
        return 1
    fi
}

assert_file_not_exists() {
    local file="$1"
    local msg="${2:-File should not exist: $file}"

    if [[ ! -f "$file" ]]; then
        return 0
    else
        error "$msg"
        return 1
    fi
}

assert_dir_exists() {
    local dir="$1"
    local msg="${2:-Directory should exist: $dir}"

    if [[ -d "$dir" ]]; then
        return 0
    else
        error "$msg"
        return 1
    fi
}

assert_contains() {
    local haystack="$1"
    local needle="$2"
    local msg="${3:-String should contain substring}"

    if [[ "$haystack" == *"$needle"* ]]; then
        return 0
    else
        error "$msg (haystack: '$haystack', needle: '$needle')"
        return 1
    fi
}

assert_success() {
    local cmd="$1"
    local msg="${2:-Command should succeed}"

    if eval "$cmd" &>/dev/null; then
        return 0
    else
        error "$msg (command: $cmd)"
        return 1
    fi
}

assert_failure() {
    local cmd="$1"
    local msg="${2:-Command should fail}"

    if ! eval "$cmd" &>/dev/null; then
        return 0
    else
        error "$msg (command: $cmd)"
        return 1
    fi
}

assert_mysql_table_exists() {
    local host="$1"
    local port="$2"
    local user="$3"
    local pass="$4"
    local database="$5"
    local table="$6"

    local query="SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='$database' AND table_name='$table'"
    local result=$(mysql_test -sN -e "$query")

    if [[ "$result" == "1" ]]; then
        return 0
    else
        error "Table $database.$table should exist"
        return 1
    fi
}

assert_mysql_row_count() {
    local host="$1"
    local port="$2"
    local user="$3"
    local pass="$4"
    local database="$5"
    local table="$6"
    local expected_count="$7"

    local query="SELECT COUNT(*) FROM $database.$table"
    local result=$(mysql_test -sN -e "$query")

    if [[ "$result" == "$expected_count" ]]; then
        return 0
    else
        error "Table $database.$table should have $expected_count rows, got $result"
        return 1
    fi
}

# Set current suite name for result tracking
set_suite_name() {
    CURRENT_SUITE_NAME="$1"
    mkdir -p "$SUITE_RESULTS_DIR"
    # Ensure print_summary is called even if tests fail
    trap 'print_summary' EXIT
}

# Test execution wrapper
run_test() {
    local test_name="$1"
    local test_func="$2"

    TESTS_RUN=$((TESTS_RUN + 1))
    info "Running: $test_name"

    if $test_func; then
        TESTS_PASSED=$((TESTS_PASSED + 1))
        success "$test_name"
    else
        TESTS_FAILED=$((TESTS_FAILED + 1))
        FAILED_TESTS+=("$test_name")
        error "$test_name"
    fi

    # Always return 0 to prevent set -e from exiting the script
    return 0
}

# Print test summary
print_summary() {
    # Ensure results directory exists
    mkdir -p "$SUITE_RESULTS_DIR" 2>/dev/null || true

    echo ""
    echo "========================================"
    echo "Test Summary"
    echo "========================================"
    echo "Total:  $TESTS_RUN"
    print_color "$GREEN" "Passed: $TESTS_PASSED"
    print_color "$RED" "Failed: $TESTS_FAILED"
    echo ""

    # Write results to JSON file if suite name is set
    if [[ -n "$CURRENT_SUITE_NAME" ]] && [[ -n "$SUITE_RESULTS_DIR" ]]; then
        local result_file="$SUITE_RESULTS_DIR/${CURRENT_SUITE_NAME}.json"
        cat > "$result_file" << EOF
{
  "suite": "$CURRENT_SUITE_NAME",
  "total": $TESTS_RUN,
  "passed": $TESTS_PASSED,
  "failed": $TESTS_FAILED,
  "failed_tests": [
EOF
        # Add failed test names
        local first=true
        for test in "${FAILED_TESTS[@]}"; do
            if [[ "$first" == "true" ]]; then
                echo "    \"$test\"" >> "$result_file"
                first=false
            else
                echo "    ,\"$test\"" >> "$result_file"
            fi
        done
        echo "  ]" >> "$result_file"
        echo "}" >> "$result_file"

        # Debug: confirm file was written
        if [[ -f "$result_file" ]]; then
            echo "[DEBUG] Test results saved to: $result_file" >&2
        else
            echo "[ERROR] Failed to write results to: $result_file" >&2
        fi
    fi

    if [[ $TESTS_FAILED -gt 0 ]]; then
        print_color "$RED" "Failed tests:"
        for test in "${FAILED_TESTS[@]}"; do
            echo "  - $test"
        done
        echo ""
        return 1
    else
        print_color "$GREEN" "All tests passed!"
        return 0
    fi
}

# Print final consolidated summary across all test suites
print_final_summary() {
    local results_dir="${1:-/tmp/dbctl_test_results}"

    # Read all result files
    local total_tests=0
    local total_passed=0
    local total_failed=0
    local -a all_failed_tests=()

    echo ""
    echo "========================================"
    echo "  dbctl Test Suite - Final Results"
    echo "========================================"
    echo ""

    # Table header
    printf "%-20s %8s %8s %8s %8s\n" "Test Suite" "Tests" "Passed" "Failed" "Status"
    printf "%s\n" "────────────────────────────────────────────────────────────────"

    # Process each result file
    for suite in test_dump test_restore test_validate test_pitr test_compression test_misc; do
        local result_file="$results_dir/${suite}.json"

        if [[ -f "$result_file" ]]; then
            # Parse JSON (simple grep/sed approach to avoid jq dependency)
            local suite_total=$(grep '"total"' "$result_file" | sed 's/[^0-9]*//g')
            local suite_passed=$(grep '"passed"' "$result_file" | sed 's/[^0-9]*//g')
            local suite_failed=$(grep '"failed"' "$result_file" | sed 's/[^0-9]*//g')

            total_tests=$((total_tests + suite_total))
            total_passed=$((total_passed + suite_passed))
            total_failed=$((total_failed + suite_failed))

            # Status checkmark or X
            local status="✓"
            [[ $suite_failed -gt 0 ]] && status="✗"

            printf "%-20s %8d %8d %8d %8s\n" "$suite" "$suite_total" "$suite_passed" "$suite_failed" "$status"

            # Collect failed tests
            if [[ $suite_failed -gt 0 ]]; then
                # Extract failed test names from JSON array
                local failed_list=$(grep -A100 '"failed_tests"' "$result_file" | grep '"' | sed 's/.*"\(.*\)".*/\1/' | grep -v failed_tests)
                while IFS= read -r test_name; do
                    [[ -n "$test_name" ]] && all_failed_tests+=("  - [$suite] $test_name")
                done <<< "$failed_list"
            fi
        else
            printf "%-20s %8s %8s %8s %8s\n" "$suite" "N/A" "N/A" "N/A" "?"
        fi
    done

    # Total row
    printf "%s\n" "────────────────────────────────────────────────────────────────"
    local overall_status="✓"
    [[ $total_failed -gt 0 ]] && overall_status="✗"
    printf "%-20s %8d %8d %8d %8s\n" "TOTAL" "$total_tests" "$total_passed" "$total_failed" "$overall_status"
    echo ""

    # Final message
    if [[ $total_failed -eq 0 ]]; then
        echo "All test suites passed! ✓"
    else
        echo "Test failures detected ✗"
        echo ""
        echo "Failed tests:"
        for failed_test in "${all_failed_tests[@]}"; do
            echo "$failed_test"
        done
    fi

    echo ""

    # Return appropriate exit code
    [[ $total_failed -eq 0 ]] && return 0 || return 1
}

# Wait for MySQL to be ready
wait_for_mysql() {
    local host="$1"
    local port="$2"
    local user="$3"
    local pass="$4"
    local timeout="${5:-60}"

    info "Waiting for MySQL at $host:$port (timeout: ${timeout}s)..."
    local elapsed=0
    local ready=false

    while [[ $elapsed -lt $timeout ]]; do
        ( mysqladmin ping -h"$host" -P"$port" -u"$user" -p"$pass" --silent >/dev/null 2>&1 ) && ready=true && break || true
        sleep 1
        ((elapsed++))
    done

    if [[ "$ready" == "true" ]]; then
        success "MySQL is ready"
        return 0
    else
        error "MySQL did not become ready within ${timeout}s"
        return 1
    fi
}

# Clean up test artifacts
cleanup_test_files() {
    local pattern="$1"
    find /tmp -maxdepth 1 -name "$pattern" -type f -mmin -60 -delete 2>/dev/null || true
    find /tmp -maxdepth 1 -name "$pattern" -type d -mmin -60 -exec rm -rf {} + 2>/dev/null || true
}

# Generate random string
random_string() {
    local length="${1:-8}"
    LC_ALL=C tr -dc 'a-z0-9' < /dev/urandom | head -c "$length"
}

# Get MySQL version
get_mysql_version() {
    local host="$1"
    local port="$2"
    local user="$3"
    local pass="$4"

    mysql_test -sN -e "SELECT VERSION()"
}

# Check if archive is valid
check_archive_integrity() {
    local archive="$1"

    if [[ ! -f "$archive" ]]; then
        return 1
    fi

    case "$archive" in
        *.tar.zst)
            zstd -t "$archive" &>/dev/null
            ;;
        *.tar.gz)
            gzip -t "$archive" &>/dev/null
            ;;
        *.tar)
            tar -tf "$archive" &>/dev/null
            ;;
        *)
            return 1
            ;;
    esac
}

# Extract archive and check for MySQL Shell dump metadata
check_mysqlsh_dump() {
    local archive="$1"
    local tmpdir=$(mktemp -d)

    case "$archive" in
        *.tar.zst)
            zstd -d < "$archive" | tar -xf - -C "$tmpdir" 2>/dev/null
            ;;
        *.tar.gz)
            tar -xzf "$archive" -C "$tmpdir" 2>/dev/null
            ;;
        *.tar)
            tar -xf "$archive" -C "$tmpdir" 2>/dev/null
            ;;
        *)
            rm -rf "$tmpdir"
            return 1
            ;;
    esac

    local result=1
    if [[ -f "$tmpdir/@.json" ]] && [[ -f "$tmpdir/@.done.json" ]]; then
        result=0
    fi

    rm -rf "$tmpdir"
    return $result
}

# Export functions
export -f print_color info success error warn
export -f assert_equals assert_not_equals assert_file_exists assert_file_not_exists
export -f assert_dir_exists assert_contains assert_success assert_failure
export -f assert_mysql_table_exists assert_mysql_row_count
export -f set_suite_name run_test print_summary print_final_summary wait_for_mysql cleanup_test_files
export -f random_string get_mysql_version check_archive_integrity check_mysqlsh_dump
