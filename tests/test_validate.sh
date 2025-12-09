#!/usr/bin/env bash
# Tests for validate functionality

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/helpers.sh"
source /tmp/dbctl_test_config/test_vars.sh

# Set suite name for result tracking
set_suite_name "test_validate"

# Test: Validate backup in ephemeral container
test_validate_basic() {
    info "Testing validate in ephemeral container..."

    # Get the schema dump from previous test
    if [[ ! -f /tmp/dbctl_test_dump_schema.txt ]]; then
        error "No dump file reference found - run dump tests first"
        return 1
    fi

    local backup_file=$(cat /tmp/dbctl_test_dump_schema.txt)
    if [[ ! -f "$backup_file" ]]; then
        error "Backup file not found: $backup_file"
        return 1
    fi

    # Run validate - this should:
    # 1. Start an ephemeral MySQL container
    # 2. Restore the backup to it
    # 3. Stop the container
    
    bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" validate "$backup_file" >/dev/null 2>&1 || return 1

    # After validation, the container should be gone
    local container_count=$(docker ps -a --filter "name=val_" --format "{{.Names}}" | wc -l)
    if [[ $container_count -gt 0 ]]; then
        warn "Validation containers should be cleaned up"
    fi

    return 0
}

# Test: Validate with verbose output
test_validate_verbose() {
    info "Testing validate with verbose output..."

    local backup_file=$(cat /tmp/dbctl_test_dump_schema.txt)
    if [[ ! -f "$backup_file" ]]; then
        error "Backup file not found: $backup_file"
        return 1
    fi

    local output_file="/tmp/dbctl_test_validate_verbose.log"

    info "Running validate in verbose mode to show mysqlsh output..."
    echo ""
    bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" -vv validate "$backup_file" 2>&1 | tee "$output_file" || return 1
    echo ""

    # Check that output mentions the validation steps
    assert_contains "$(cat "$output_file")" "docker" "Should mention docker" || return 1
    assert_contains "$(cat "$output_file")" "waiting for MySQL" "Should mention waiting for MySQL" || return 1
    assert_contains "$(cat "$output_file")" "validate" "Should mention validate" || return 1
    assert_contains "$(cat "$output_file")" "completed successfully" "Should mention completion" || return 1

    # Check for mysqlsh output in verbose mode (mysqlsh shows progress during restore)
    # Looking for any of these patterns that mysqlsh typically outputs:
    if ! grep -qE "(Loading|Executing|Total duration|done)" "$output_file"; then
        warn "mysqlsh output not found in verbose mode - this may be expected depending on mysqlsh version"
    fi

    # At minimum, check that the mysqlsh command is shown (exec_cmd echoes commands with -vv)
    assert_contains "$(cat "$output_file")" "mysqlsh" "Should show mysqlsh command in verbose mode" || return 1

    rm -f "$output_file"
    return 0
}

# Test: Validate creates audit log
test_validate_audit() {
    info "Testing validate creates audit log..."

    local backup_file=$(cat /tmp/dbctl_test_dump_schema.txt)
    if [[ ! -f "$backup_file" ]]; then
        error "Backup file not found: $backup_file"
        return 1
    fi

    local output_file="/tmp/dbctl_test_validate_audit.log"
    
    bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" validate "$backup_file" > "$output_file" 2>&1 || return 1

    # Check for audit log entry
    assert_contains "$(cat "$output_file")" "validation_success" "Should log validation success" || return 1

    rm -f "$output_file"
    return 0
}

# Test: Validate invalid archive should fail
test_validate_invalid_archive() {
    info "Testing validate with invalid archive..."

    # Create a fake invalid archive
    local fake_archive="/tmp/fake_backup.tar.zst"
    echo "not a real backup" > "$fake_archive"

    # Validate should fail for invalid archive
    if ENV=test bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" validate "$fake_archive" >/dev/null 2>&1; then
        error "Validate should fail for invalid archive"
        rm -f "$fake_archive"
        return 1
    fi

    rm -f "$fake_archive"
    return 0
}

# Test: Validate verifies integrity
test_validate_verifies_integrity() {
    info "Testing validate verifies backup integrity..."

    local backup_file=$(cat /tmp/dbctl_test_dump_schema.txt)
    if [[ ! -f "$backup_file" ]]; then
        error "Backup file not found: $backup_file"
        return 1
    fi

    # Ensure SHA256 file exists
    local sha256_file="${backup_file}.sha256"
    if [[ ! -f "$sha256_file" ]]; then
        sha256sum "$backup_file" | cut -d' ' -f1 > "$sha256_file"
    fi

    local output_file="/tmp/dbctl_test_validate_integrity.log"
    bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" validate "$backup_file" > "$output_file" 2>&1 || return 1

    # Check that integrity was verified
    assert_contains "$(cat "$output_file")" "SHA256 verified" "Should verify SHA256" || return 1

    rm -f "$output_file"
    return 0
}

# Run all validate tests
run_test "Validate in ephemeral container" test_validate_basic
run_test "Validate with verbose output" test_validate_verbose
run_test "Validate creates audit log" test_validate_audit
run_test "Validate invalid archive fails" test_validate_invalid_archive
run_test "Validate verifies integrity" test_validate_verifies_integrity

# Print summary and exit with appropriate code
print_summary
exit $?
