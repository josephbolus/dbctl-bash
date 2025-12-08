#!/usr/bin/env bash
# Main test runner for dbctl

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/helpers.sh"

# Configuration
RUN_SETUP="${RUN_SETUP:-true}"
RUN_TEARDOWN="${RUN_TEARDOWN:-true}"
PRESERVE_TEST_DATA="${PRESERVE_TEST_DATA:-false}"

# Test suites
declare -a TEST_SUITES=(
    "test_dump.sh"
    "test_restore.sh"
    "test_validate.sh"
    "test_pitr.sh"
    "test_compression.sh"
    "test_misc.sh"
)

# Results directory
RESULTS_DIR="/tmp/dbctl_test_results"
rm -rf "$RESULTS_DIR" 2>/dev/null || true
mkdir -p "$RESULTS_DIR"

print_banner() {
    echo "========================================"
    echo "        dbctl Test Suite"
    echo "========================================"
    echo ""
}

run_setup() {
    info "Setting up test environment..."
    if ! bash "$SCRIPT_DIR/setup.sh"; then
        error "Failed to set up test environment"
        exit 1
    fi
    echo ""
}

run_teardown() {
    info "Tearing down test environment..."
    PRESERVE_TEST_DATA="$PRESERVE_TEST_DATA" bash "$SCRIPT_DIR/teardown.sh"
    echo ""
}

run_test_suite() {
    local test_file="$1"
    local test_name="${test_file%.sh}"

    print_color "$BLUE" "========================================"
    print_color "$BLUE" "  Running: $test_name"
    print_color "$BLUE" "========================================"
    echo ""

    if [[ ! -f "$SCRIPT_DIR/$test_file" ]]; then
        error "Test file not found: $test_file"
        return 1
    fi

    # Pass suite name to test script
    CURRENT_SUITE_NAME="$test_name" bash "$SCRIPT_DIR/$test_file"
    echo ""
}

show_usage() {
    cat << EOF
Usage: $0 [OPTIONS] [TEST_SUITE...]

Run the dbctl test suite.

Options:
  --no-setup          Skip test environment setup
  --no-teardown       Skip test environment teardown
  --preserve-data     Preserve test data after completion
  -h, --help          Show this help message

Test Suites:
  dump                Run dump tests
  restore             Run restore tests
  validate            Run validate tests
  pitr                Run PITR tests
  compression         Run compression tests
  misc                Run miscellaneous tests

Examples:
  $0                        # Run all tests
  $0 dump restore           # Run only dump and restore tests
  $0 --no-teardown          # Run all tests but keep environment running
  $0 --preserve-data dump   # Run dump tests and preserve test data

Environment Variables:
  RUN_SETUP=false           # Skip setup (same as --no-setup)
  RUN_TEARDOWN=false        # Skip teardown (same as --no-teardown)
  PRESERVE_TEST_DATA=true   # Preserve test data (same as --preserve-data)

EOF
    exit 0
}

main() {
    local specific_tests=()

    # Parse arguments
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --no-setup)
                RUN_SETUP=false
                shift
                ;;
            --no-teardown)
                RUN_TEARDOWN=false
                shift
                ;;
            --preserve-data)
                PRESERVE_TEST_DATA=true
                shift
                ;;
            -h|--help)
                show_usage
                ;;
            dump|restore|validate|pitr|compression|misc)
                specific_tests+=("test_$1.sh")
                shift
                ;;
            *)
                error "Unknown option: $1"
                show_usage
                ;;
        esac
    done

    # If specific tests were requested, use those; otherwise run all
    if [[ ${#specific_tests[@]} -gt 0 ]]; then
        TEST_SUITES=("${specific_tests[@]}")
    fi

    print_banner

    # Setup
    if [[ "$RUN_SETUP" == "true" ]]; then
        run_setup
    else
        warn "Skipping test environment setup"
        echo ""
    fi

    # Load test environment variables
    if [[ -f /tmp/dbctl_test_config/test_vars.sh ]]; then
        source /tmp/dbctl_test_config/test_vars.sh
        success "Test environment variables loaded"
        echo ""
    else
        error "Test environment not set up. Run setup.sh first or enable RUN_SETUP."
        exit 1
    fi

    # Run test suites
    local suite_failures=0
    for test_suite in "${TEST_SUITES[@]}"; do
        if ! run_test_suite "$test_suite"; then
            suite_failures=$((suite_failures + 1))
        fi
    done

    # Print final consolidated summary
    if print_final_summary "$RESULTS_DIR"; then
        # Clean up results directory on success
        rm -rf "$RESULTS_DIR" 2>/dev/null || true
    else
        # Keep results directory on failure for debugging
        :
    fi

    # Teardown
    if [[ "$RUN_TEARDOWN" == "true" ]]; then
        run_teardown
    else
        warn "Skipping test environment teardown"
        info "To manually teardown: bash $SCRIPT_DIR/teardown.sh"
        echo ""
    fi

    # Exit with appropriate status
    if [[ $suite_failures -gt 0 ]]; then
        exit 1
    else
        exit 0
    fi
}

# Handle interrupts gracefully
trap 'echo ""; warn "Tests interrupted"; run_teardown; exit 130' INT TERM

# Run main
main "$@"
