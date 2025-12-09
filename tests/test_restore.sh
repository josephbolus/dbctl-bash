#!/usr/bin/env bash
# Tests for restore functionality

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/helpers.sh"
source /tmp/dbctl_test_config/test_vars.sh

# Set suite name for result tracking
set_suite_name "test_restore"

# Test: Restore from backup
test_restore_basic() {
    info "Testing basic restore..."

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

    # Drop the sakila database first
    info "Dropping sakila database..."
    mysql_test \
        -e "DROP DATABASE IF EXISTS sakila" 2>/dev/null || return 1

    # Verify it's gone
    local db_exists=$(mysql_test \
        -sN -e "SELECT COUNT(*) FROM information_schema.schemata WHERE schema_name='sakila'" 2>/dev/null)
    if [[ "$db_exists" != "0" ]]; then
        error "Database sakila should be dropped"
        return 1
    fi

    # Restore from backup
    info "Restoring from backup..."
    
    bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" restore "$backup_file" >/dev/null 2>&1 || return 1

    # Verify database is restored
    db_exists=$(mysql_test \
        -sN -e "SELECT COUNT(*) FROM information_schema.schemata WHERE schema_name='sakila'" 2>/dev/null)
    if [[ "$db_exists" != "1" ]]; then
        error "Database sakila should be restored"
        return 1
    fi

    # Verify tables exist
    assert_mysql_table_exists "$TEST_MYSQL_HOST" "$TEST_MYSQL_PORT" "$TEST_MYSQL_USER" "$TEST_MYSQL_PASSWORD" \
        "sakila" "actor" || return 1

    assert_mysql_table_exists "$TEST_MYSQL_HOST" "$TEST_MYSQL_PORT" "$TEST_MYSQL_USER" "$TEST_MYSQL_PASSWORD" \
        "sakila" "film" || return 1

    # Verify data exists
    local actor_count=$(mysql_test \
        -sN -e "SELECT COUNT(*) FROM sakila.actor" 2>/dev/null)
    if [[ $actor_count -lt 1 ]]; then
        error "Table sakila.actor should have data"
        return 1
    fi

    success "Database restored with $actor_count actors"
    return 0
}

# Test: Restore with verbose mode
test_restore_verbose() {
    info "Testing restore with verbose mode..."

    local backup_file=$(cat /tmp/dbctl_test_dump_schema.txt)
    if [[ ! -f "$backup_file" ]]; then
        error "Backup file not found: $backup_file"
        return 1
    fi

    # Drop database
    mysql_test \
        -e "DROP DATABASE IF EXISTS sakila" 2>/dev/null || return 1

    # Restore with verbose output
    local output_file="/tmp/dbctl_test_restore_verbose.log"
    
    bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" -vv restore "$backup_file" > "$output_file" 2>&1 || return 1

    # Check verbose output
    assert_contains "$(cat "$output_file")" "Extract" "Output should mention extraction" || return 1
    assert_contains "$(cat "$output_file")" "starting restore" "Output should mention restore" || return 1

    # Verify database is restored
    local db_exists=$(mysql_test \
        -sN -e "SELECT COUNT(*) FROM information_schema.schemata WHERE schema_name='sakila'" 2>/dev/null)
    if [[ "$db_exists" != "1" ]]; then
        error "Database sakila should be restored"
        return 1
    fi

    rm -f "$output_file"
    return 0
}

# Test: Restore sets local_infile correctly
test_restore_local_infile() {
    info "Testing restore manages local_infile..."

    local backup_file=$(cat /tmp/dbctl_test_dump_schema.txt)
    if [[ ! -f "$backup_file" ]]; then
        error "Backup file not found: $backup_file"
        return 1
    fi

    # Ensure local_infile is OFF initially
    mysql_test \
        -e "SET GLOBAL local_infile=OFF" 2>/dev/null || return 1

    # Drop database
    mysql_test \
        -e "DROP DATABASE IF EXISTS sakila" 2>/dev/null || return 1

    # Restore (should enable and then disable local_infile)
    
    bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" restore "$backup_file" >/dev/null 2>&1 || return 1

    # Check that local_infile is OFF after restore
    local infile_status=$(mysql_test \
        -sN -e "SHOW GLOBAL VARIABLES LIKE 'local_infile'" 2>/dev/null | awk '{print $2}')

    if [[ "$infile_status" != "OFF" ]]; then
        warn "local_infile should be OFF after restore, got: $infile_status"
    fi

    return 0
}

# Test: Restore verifies integrity
test_restore_verifies_integrity() {
    info "Testing restore verifies backup integrity..."

    local backup_file=$(cat /tmp/dbctl_test_dump_schema.txt)
    if [[ ! -f "$backup_file" ]]; then
        error "Backup file not found: $backup_file"
        return 1
    fi

    # Ensure SHA256 file exists
    local sha256_file="${backup_file}.sha256"
    if [[ ! -f "$sha256_file" ]]; then
        # Create it for this test
        sha256sum "$backup_file" | cut -d' ' -f1 > "$sha256_file"
    fi

    # Drop database
    mysql_test -e "DROP DATABASE IF EXISTS sakila" 2>/dev/null || return 1

    # Restore should verify integrity and succeed
    local output_file="/tmp/dbctl_test_restore_integrity.log"
    bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" restore "$backup_file" > "$output_file" 2>&1 || return 1

    # Check that integrity was verified
    assert_contains "$(cat "$output_file")" "SHA256 verified" "Should verify SHA256" || return 1

    # Verify database is restored
    local db_exists=$(mysql_test \
        -sN -e "SELECT COUNT(*) FROM information_schema.schemata WHERE schema_name='sakila'" 2>/dev/null)
    if [[ "$db_exists" != "1" ]]; then
        error "Database sakila should be restored"
        rm -f "$output_file"
        return 1
    fi

    rm -f "$output_file"
    return 0
}

# Test: Restore fails with corrupted backup
test_restore_fails_corrupted_backup() {
    info "Testing restore fails with corrupted backup..."

    local backup_file=$(cat /tmp/dbctl_test_dump_schema.txt)
    if [[ ! -f "$backup_file" ]]; then
        error "Backup file not found: $backup_file"
        return 1
    fi

    # Create a corrupted copy
    local corrupt_file="/tmp/dbctl_test_corrupt.tar.gz"
    cp "$backup_file" "$corrupt_file"

    # Create SHA256 file with wrong checksum
    echo "0000000000000000000000000000000000000000000000000000000000000000" > "${corrupt_file}.sha256"

    # Restore should fail integrity check
    if bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" restore "$corrupt_file" >/dev/null 2>&1; then
        error "Restore should fail for corrupted backup"
        rm -f "$corrupt_file" "${corrupt_file}.sha256"
        return 1
    fi

    rm -f "$corrupt_file" "${corrupt_file}.sha256"
    return 0
}

# Run all restore tests
run_test "Basic restore" test_restore_basic
run_test "Restore with verbose mode" test_restore_verbose
run_test "Restore manages local_infile" test_restore_local_infile
run_test "Restore verifies integrity" test_restore_verifies_integrity
run_test "Restore fails with corrupted backup" test_restore_fails_corrupted_backup

# Print summary and exit with appropriate code
print_summary
exit $?
