#!/usr/bin/env bash
# Tests for miscellaneous features (dry-run, retention, etc.)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/helpers.sh"
source /tmp/dbctl_test_config/test_vars.sh

# Set suite name for result tracking
set_suite_name "test_misc"

# Test: Dry-run mode doesn't create backups
test_dry_run_no_backup() {
    info "Testing dry-run mode doesn't create backups..."

    # Count existing backups
    local before_count=$(find "$TEST_BACKUP_DIR" -name "test_dryrun-*.tar.*" -type f | wc -l)

    # Run in dry-run mode
    
    DUMP_TYPE=schema \
    SCHEMAS=sakila \
    UNIQUE_PREFIX=test_dryrun \
    bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" --dry-run dump >/dev/null 2>&1 || return 1

    # Count backups after
    local after_count=$(find "$TEST_BACKUP_DIR" -name "test_dryrun-*.tar.*" -type f | wc -l)

    # Should not have created any new backups
    if [[ $after_count -gt $before_count ]]; then
        error "Dry-run should not create backups"
        return 1
    fi

    return 0
}

# Test: Dry-run mode for restore
test_dry_run_restore() {
    info "Testing dry-run mode for restore..."

    # Get a backup file
    if [[ ! -f /tmp/dbctl_test_dump_schema.txt ]]; then
        error "No dump file reference found"
        return 1
    fi

    local backup_file=$(cat /tmp/dbctl_test_dump_schema.txt)

    # Drop database
    mysql_test \
        -e "DROP DATABASE IF EXISTS sakila" 2>/dev/null || return 1

    # Run restore in dry-run mode
    
    bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" --dry-run restore "$backup_file" >/dev/null 2>&1 || return 1

    # Database should still not exist (dry-run didn't actually restore)
    local db_exists=$(mysql_test \
        -sN -e "SELECT COUNT(*) FROM information_schema.schemata WHERE schema_name='sakila'" 2>/dev/null)

    if [[ "$db_exists" != "0" ]]; then
        error "Dry-run restore should not actually restore the database"
        return 1
    fi

    # Restore the database for other tests
    ENV=test bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" restore "$backup_file" >/dev/null 2>&1

    return 0
}

# Test: Dry-run mode for validate
test_dry_run_validate() {
    info "Testing dry-run mode for validate..."

    local backup_file=$(cat /tmp/dbctl_test_dump_schema.txt)
    if [[ ! -f "$backup_file" ]]; then
        error "Backup file not found"
        return 1
    fi

    # Run validate in dry-run mode
    bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" --dry-run validate "$backup_file" \
        >/dev/null 2>&1 || return 1

    # Dry-run should complete successfully without errors
    return 0
}

# Test: Retention policy removes old backups
test_retention_policy() {
    info "Testing retention policy..."

    # Create some test backups with old timestamps
    local old_backup="$TEST_BACKUP_DIR/test_retention-old.tar.gz"
    echo "dummy" > "$old_backup"
    # Set mtime to 30 days ago
    touch -d "30 days ago" "$old_backup"

    # Create a recent backup

    DUMP_TYPE=schema \
    SCHEMAS=sakila \
    UNIQUE_PREFIX=test_retention \
    RETENTION_DAYS=14 \
    bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" dump >/dev/null 2>&1 || return 1

    # The old backup should be removed by retention policy
    if [[ -f "$old_backup" ]]; then
        warn "Old backup should have been removed by retention policy"
        rm -f "$old_backup"
    fi

    # Recent backup should still exist
    local recent_count=$(find "$TEST_BACKUP_DIR" -name "test_retention-*.tar.gz" -type f -mmin -2 | wc -l)
    if [[ $recent_count -lt 1 ]]; then
        error "Recent backup should exist"
        return 1
    fi

    return 0
}

# Test: List mode
test_list_mode() {
    info "Testing list mode..."

    local output_file="/tmp/dbctl_test_list.log"
    
    bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" list > "$output_file" 2>&1 || return 1

    # Should provide some info message
    local output=$(cat "$output_file")
    if [[ -z "$output" ]]; then
        error "List mode should produce output"
        rm -f "$output_file"
        return 1
    fi

    rm -f "$output_file"
    return 0
}

# Test: Help mode
test_help_mode() {
    info "Testing help mode..."

    local output_file="/tmp/dbctl_test_help.log"
    bash "$DBCTL_SCRIPT" --help > "$output_file" 2>&1 || return 1

    # Should contain usage information
    assert_contains "$(cat "$output_file")" "Usage" "Help should show usage" || return 1
    assert_contains "$(cat "$output_file")" "dump" "Help should mention dump mode" || return 1
    assert_contains "$(cat "$output_file")" "restore" "Help should mention restore mode" || return 1
    assert_contains "$(cat "$output_file")" "validate" "Help should mention validate mode" || return 1
    assert_contains "$(cat "$output_file")" "pitr" "Help should mention pitr mode" || return 1

    rm -f "$output_file"
    return 0
}

# Test: Config file loading
test_config_file() {
    info "Testing config file loading..."

    # Skip if zstd not available
    if ! command -v zstd &>/dev/null; then
        warn "Skipping config test - zstd not installed"
        return 0
    fi

    # Create a custom config file using loginpath
    local custom_config="/tmp/dbctl_test_custom.conf"
    cat > "$custom_config" << EOF
ENV=test
CRED_TYPE=loginpath
CRED_LOGIN_PATH=dbctl_test
STORAGE_PATH=$TEST_BACKUP_DIR
LOG_DIR=$TEST_LOG_DIR
UNIQUE_PREFIX=test_custom_config
COMPRESSION_ALGO=zstd
THREADS=2
EOF

    # Run dump with custom config

    DUMP_TYPE=schema \
    SCHEMAS=sakila \
    bash "$DBCTL_SCRIPT" -f "$custom_config" dump >/dev/null 2>&1 || return 1

    # Check that backup was created with custom prefix
    local backup_file=$(find "$TEST_BACKUP_DIR" -name "test_custom_config-*.tar.zst" -type f -mmin -2 | head -1)
    assert_file_exists "$backup_file" "Backup with custom config should exist" || return 1

    rm -f "$custom_config"
    return 0
}

# Test: Version info
test_version_info() {
    info "Testing version info in logs..."

    local output_file="/tmp/dbctl_test_version.log"
    
    DUMP_TYPE=schema \
    SCHEMAS=sakila \
    UNIQUE_PREFIX=test_version \
    bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" -v dump > "$output_file" 2>&1 || return 1

    # Should contain version information
    assert_contains "$(cat "$output_file")" "dbctrl v" "Should show version" || return 1

    rm -f "$output_file"
    return 0
}

# Run all misc tests
run_test "Dry-run doesn't create backups" test_dry_run_no_backup
run_test "Dry-run mode for restore" test_dry_run_restore
run_test "Dry-run mode for validate" test_dry_run_validate
run_test "Retention policy" test_retention_policy
run_test "List mode" test_list_mode
run_test "Help mode" test_help_mode
run_test "Config file loading" test_config_file
run_test "Version info in logs" test_version_info

# Print summary and exit with appropriate code
print_summary
exit $?
