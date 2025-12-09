#!/usr/bin/env bash
# Tests for dump functionality

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/helpers.sh"
source /tmp/dbctl_test_config/test_vars.sh

# Set suite name for result tracking
set_suite_name "test_dump"

# Test: Schema dump
test_dump_schema() {
    info "Testing schema dump..."

    # Run dump
    DUMP_TYPE=schema \
    SCHEMAS=sakila \
    bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" dump >/dev/null 2>&1 || return 1

    # Check that backup was created
    local backup_file=$(find "$TEST_BACKUP_DIR" -name "test-*.tar.gz" -type f -mmin -2 | head -1)
    assert_file_exists "$backup_file" "Backup file should exist" || return 1

    # Check archive integrity
    check_archive_integrity "$backup_file" || return 1

    # Check that it's a valid MySQL Shell dump
    check_mysqlsh_dump "$backup_file" || return 1

    # Store for later tests
    echo "$backup_file" > /tmp/dbctl_test_dump_schema.txt

    return 0
}

# Test: Table dump
test_dump_table() {
    info "Testing table dump..."

    # Run dump for specific tables
    
    DUMP_TYPE=table \
    TABLES="sakila.actor sakila.film" \
    UNIQUE_PREFIX=test_table \
    bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" dump >/dev/null 2>&1 || return 1

    # Check that backup was created
    local backup_file=$(find "$TEST_BACKUP_DIR" -name "test_table-*.tar.gz" -type f -mmin -2 | head -1)
    assert_file_exists "$backup_file" "Table dump backup should exist" || return 1

    # Check archive integrity
    check_archive_integrity "$backup_file" || return 1

    return 0
}

# Test: Dump with verbose mode
test_dump_verbose() {
    info "Testing dump with verbose mode..."

    local output_file="/tmp/dbctl_test_verbose_output.log"
    
    DUMP_TYPE=schema \
    SCHEMAS=sakila \
    UNIQUE_PREFIX=test_verbose \
    bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" -vv dump > "$output_file" 2>&1 || return 1

    # Check that verbose output contains expected strings
    assert_contains "$(cat "$output_file")" "starting dump" "Output should contain 'starting dump'" || return 1
    assert_contains "$(cat "$output_file")" "dump complete" "Output should contain 'dump complete'" || return 1

    # Check that backup was created
    local backup_file=$(find "$TEST_BACKUP_DIR" -name "test_verbose-*.tar.gz" -type f -mmin -2 | head -1)
    assert_file_exists "$backup_file" "Verbose dump backup should exist" || return 1

    rm -f "$output_file"
    return 0
}

# Test: Dump creates log file
test_dump_creates_log() {
    info "Testing dump creates log file..."

    # Clear old logs
    rm -f "$TEST_LOG_DIR"/*.log

    
    DUMP_TYPE=schema \
    SCHEMAS=sakila \
    UNIQUE_PREFIX=test_log \
    bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" dump >/dev/null 2>&1 || return 1

    # Check that log file was created
    local log_count=$(find "$TEST_LOG_DIR" -name "backup_*.log" -type f -mmin -2 | wc -l)
    if [[ $log_count -lt 1 ]]; then
        error "Log file should be created"
        return 1
    fi

    return 0
}

# Test: Dump with unique timestamps
test_dump_unique_names() {
    info "Testing dump creates unique timestamped backups..."

    # Create first dump
    
    DUMP_TYPE=schema \
    SCHEMAS=sakila \
    UNIQUE_PREFIX=test_unique \
    UNIQUE=true \
    bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" dump >/dev/null 2>&1 || return 1

    sleep 2

    # Create second dump
    
    DUMP_TYPE=schema \
    SCHEMAS=sakila \
    UNIQUE_PREFIX=test_unique \
    UNIQUE=true \
    bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" dump >/dev/null 2>&1 || return 1

    # Check that two different files were created
    local backup_count=$(find "$TEST_BACKUP_DIR" -name "test_unique-*.tar.gz" -type f -mmin -2 | wc -l)
    if [[ $backup_count -lt 2 ]]; then
        error "Should have created 2 unique backup files, found $backup_count"
        return 1
    fi

    return 0
}

# Test: Dump without unique (should overwrite)
test_dump_no_unique() {
    info "Testing dump without unique (overwrites)..."

    # Create a temporary config with unique=false
    local no_unique_config="/tmp/dbctl_test_config/test_no_unique.env"
    cat "$TEST_CONFIG_FILE" > "$no_unique_config"
    echo "UNIQUE=false" >> "$no_unique_config"
    echo "UNIQUE_PREFIX=test_no_unique" >> "$no_unique_config"

    local backup_name="$TEST_BACKUP_DIR/test_no_unique.tar.gz"

    # Create first dump

    DUMP_TYPE=schema \
    SCHEMAS=sakila \
    bash "$DBCTL_SCRIPT" -f "$no_unique_config" dump >/dev/null 2>&1 || return 1

    local first_size=$(stat -c%s "$backup_name" 2>/dev/null || echo 0)
    local first_mtime=$(stat -c%Y "$backup_name" 2>/dev/null || echo 0)

    sleep 2

    # Create second dump

    DUMP_TYPE=schema \
    SCHEMAS=sakila \
    bash "$DBCTL_SCRIPT" -f "$no_unique_config" dump >/dev/null 2>&1 || return 1

    local second_mtime=$(stat -c%Y "$backup_name" 2>/dev/null || echo 0)

    # Check that file was updated
    if [[ $second_mtime -le $first_mtime ]]; then
        error "Backup file should have been overwritten (newer mtime)"
        rm -f "$no_unique_config"
        return 1
    fi

    rm -f "$no_unique_config"
    return 0
}

# Test: Dump creates SHA256 sidecar file
test_dump_creates_sha256() {
    info "Testing dump creates SHA256 sidecar file..."

    DUMP_TYPE=schema \
    SCHEMAS=sakila \
    UNIQUE_PREFIX=test_sha256 \
    bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" dump >/dev/null 2>&1 || return 1

    # Find the backup file (exclude .sha256 sidecar files)
    local backup_file=$(find "$TEST_BACKUP_DIR" -name "test_sha256-*.tar.*" -type f -mmin -2 ! -name "*.sha256" | head -1)
    assert_file_exists "$backup_file" "Backup should exist" || return 1

    # Check SHA256 sidecar file exists
    local sha256_file="${backup_file}.sha256"
    assert_file_exists "$sha256_file" "SHA256 sidecar file should exist" || return 1

    # Verify SHA256 file contains valid checksum (64 hex characters)
    local sha256_content=$(cat "$sha256_file")
    if [[ ! "$sha256_content" =~ ^[a-f0-9]{64}$ ]]; then
        error "SHA256 file should contain 64 hex characters"
        return 1
    fi

    # Verify the checksum is correct
    local actual_sha=$(sha256sum "$backup_file" | cut -d' ' -f1)
    if [[ "$sha256_content" != "$actual_sha" ]]; then
        error "SHA256 mismatch: file says $sha256_content, actual is $actual_sha"
        return 1
    fi

    success "SHA256 sidecar file is correct"
    return 0
}

# Run all dump tests
run_test "Schema dump" test_dump_schema
run_test "Table dump" test_dump_table
run_test "Dump with verbose mode" test_dump_verbose
run_test "Dump creates log file" test_dump_creates_log
run_test "Dump with unique timestamps" test_dump_unique_names
run_test "Dump without unique" test_dump_no_unique
run_test "Dump creates SHA256 sidecar" test_dump_creates_sha256

# Print summary and exit with appropriate code
print_summary
exit $?
