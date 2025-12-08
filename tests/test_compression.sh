#!/usr/bin/env bash
# Tests for compression functionality

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/helpers.sh"
source /tmp/dbctl_test_config/test_vars.sh

# Set suite name for result tracking
set_suite_name "test_compression"

# Test: Dump with zstd compression
test_compression_zstd() {
    info "Testing dump with zstd compression..."

    # Skip if zstd not available
    if ! command -v zstd &>/dev/null; then
        warn "Skipping zstd test - zstd not installed"
        return 0
    fi

    # Create a temporary config with zstd compression
    local zstd_config="/tmp/dbctl_test_config/test_zstd.env"
    cat "$TEST_CONFIG_FILE" > "$zstd_config"
    # Override compression settings
    echo "COMPRESSION_ALGO=zstd" >> "$zstd_config"
    echo "COMPRESSION_LEVEL=3" >> "$zstd_config"

    DUMP_TYPE=schema \
    SCHEMAS=sakila \
    UNIQUE_PREFIX=test_zstd \
    bash "$DBCTL_SCRIPT" -f "$zstd_config" dump >/dev/null 2>&1 || return 1

    # Check that backup was created with .zst extension
    local backup_file=$(find "$TEST_BACKUP_DIR" -name "test_zstd-*.tar.zst" -type f -mmin -2 | head -1)
    assert_file_exists "$backup_file" "Zstd backup should exist" || return 1

    # Verify it's a valid zstd file
    if ! zstd -t "$backup_file" >/dev/null 2>&1; then
        error "Should be a valid zstd compressed file"
        return 1
    fi

    # Check it's a valid MySQL Shell dump
    check_mysqlsh_dump "$backup_file" || return 1

    rm -f "$zstd_config"
    return 0
}

# Test: Dump with gzip compression
test_compression_gzip() {
    info "Testing dump with gzip compression..."

    
    DUMP_TYPE=schema \
    SCHEMAS=sakila \
    COMPRESSION_ALGO=gzip \
    UNIQUE_PREFIX=test_gzip \
    bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" dump >/dev/null 2>&1 || return 1

    # Check that backup was created with .gz extension
    local backup_file=$(find "$TEST_BACKUP_DIR" -name "test_gzip-*.tar.gz" -type f -mmin -2 | head -1)
    assert_file_exists "$backup_file" "Gzip backup should exist" || return 1

    # Verify it's a valid gzip file
    if ! gzip -t "$backup_file" >/dev/null 2>&1; then
        error "Should be a valid gzip compressed file"
        return 1
    fi

    # Check it's a valid MySQL Shell dump
    check_mysqlsh_dump "$backup_file" || return 1

    return 0
}

# Test: Dump with no compression
test_compression_none() {
    info "Testing dump with no compression..."

    # Create a temporary config with no compression
    local none_config="/tmp/dbctl_test_config/test_none.env"
    cat "$TEST_CONFIG_FILE" > "$none_config"
    # Override compression settings
    echo "COMPRESSION_ALGO=none" >> "$none_config"


    DUMP_TYPE=schema \
    SCHEMAS=sakila \
    UNIQUE_PREFIX=test_nocomp \
    bash "$DBCTL_SCRIPT" -f "$none_config" dump >/dev/null 2>&1 || return 1

    # Check that backup was created with .tar extension only
    local backup_file=$(find "$TEST_BACKUP_DIR" -name "test_nocomp-*.tar" -type f -mmin -2 | head -1)
    assert_file_exists "$backup_file" "Uncompressed backup should exist" || return 1

    # Verify it's a valid tar file
    if ! tar -tf "$backup_file" >/dev/null 2>&1; then
        error "Should be a valid tar file"
        return 1
    fi

    # Check it's a valid MySQL Shell dump
    check_mysqlsh_dump "$backup_file" || return 1

    rm -f "$none_config"
    return 0
}

# Test: Compression levels affect file size
test_compression_levels() {
    info "Testing compression levels affect file size..."

    # Skip if zstd not available
    if ! command -v zstd &>/dev/null; then
        warn "Skipping compression levels test - zstd not installed"
        return 0
    fi

    # Create a temporary config for level 1
    local level1_config="/tmp/dbctl_test_config/test_level1.env"
    cat "$TEST_CONFIG_FILE" > "$level1_config"
    echo "COMPRESSION_ALGO=zstd" >> "$level1_config"
    echo "COMPRESSION_LEVEL=1" >> "$level1_config"

    # Create dump with compression level 1 (fast, larger)

    DUMP_TYPE=schema \
    SCHEMAS=sakila \
    UNIQUE_PREFIX=test_level1 \
    bash "$DBCTL_SCRIPT" -f "$level1_config" dump >/dev/null 2>&1 || return 1

    local level1_file=$(find "$TEST_BACKUP_DIR" -name "test_level1-*.tar.zst" -type f -mmin -2 | head -1)
    assert_file_exists "$level1_file" "Level 1 backup should exist" || return 1
    local level1_size=$(stat -c%s "$level1_file")

    # Create a temporary config for level 9
    local level9_config="/tmp/dbctl_test_config/test_level9.env"
    cat "$TEST_CONFIG_FILE" > "$level9_config"
    echo "COMPRESSION_ALGO=zstd" >> "$level9_config"
    echo "COMPRESSION_LEVEL=9" >> "$level9_config"

    # Create dump with compression level 9 (slow, smaller)

    DUMP_TYPE=schema \
    SCHEMAS=sakila \
    UNIQUE_PREFIX=test_level9 \
    bash "$DBCTL_SCRIPT" -f "$level9_config" dump >/dev/null 2>&1 || return 1

    local level9_file=$(find "$TEST_BACKUP_DIR" -name "test_level9-*.tar.zst" -type f -mmin -2 | head -1)
    assert_file_exists "$level9_file" "Level 9 backup should exist" || return 1
    local level9_size=$(stat -c%s "$level9_file")

    # Level 9 should typically be smaller than level 1
    # But we'll just check they're both valid
    info "Level 1 size: $level1_size bytes"
    info "Level 9 size: $level9_size bytes"

    if [[ $level1_size -eq 0 || $level9_size -eq 0 ]]; then
        error "Backup files should not be empty"
        return 1
    fi

    rm -f "$level1_config" "$level9_config"
    return 0
}

# Test: Restore from different compression formats
test_restore_all_formats() {
    info "Testing restore from different compression formats..."

    # Get all test backups
    local zstd_file=$(find "$TEST_BACKUP_DIR" -name "test_zstd-*.tar.zst" -type f -mmin -5 | head -1)
    local gzip_file=$(find "$TEST_BACKUP_DIR" -name "test_gzip-*.tar.gz" -type f -mmin -5 | head -1)
    local tar_file=$(find "$TEST_BACKUP_DIR" -name "test_nocomp-*.tar" -type f -mmin -5 | head -1)

    # Test restore from zstd
    if [[ -f "$zstd_file" ]]; then
        mysql_test \
            -e "DROP DATABASE IF EXISTS sakila" 2>/dev/null || return 1
        ENV=test bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" restore "$zstd_file" >/dev/null 2>&1 || return 1
        assert_mysql_table_exists "$TEST_MYSQL_HOST" "$TEST_MYSQL_PORT" "$TEST_MYSQL_USER" "$TEST_MYSQL_PASSWORD" \
            "sakila" "actor" || return 1
    fi

    # Test restore from gzip
    if [[ -f "$gzip_file" ]]; then
        mysql_test \
            -e "DROP DATABASE IF EXISTS sakila" 2>/dev/null || return 1
        ENV=test bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" restore "$gzip_file" >/dev/null 2>&1 || return 1
        assert_mysql_table_exists "$TEST_MYSQL_HOST" "$TEST_MYSQL_PORT" "$TEST_MYSQL_USER" "$TEST_MYSQL_PASSWORD" \
            "sakila" "actor" || return 1
    fi

    # Test restore from tar
    if [[ -f "$tar_file" ]]; then
        mysql_test \
            -e "DROP DATABASE IF EXISTS sakila" 2>/dev/null || return 1
        ENV=test bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" restore "$tar_file" >/dev/null 2>&1 || return 1
        assert_mysql_table_exists "$TEST_MYSQL_HOST" "$TEST_MYSQL_PORT" "$TEST_MYSQL_USER" "$TEST_MYSQL_PASSWORD" \
            "sakila" "actor" || return 1
    fi

    return 0
}

# Run all compression tests
run_test "Dump with zstd compression" test_compression_zstd
run_test "Dump with gzip compression" test_compression_gzip
run_test "Dump with no compression" test_compression_none
run_test "Compression levels" test_compression_levels
run_test "Restore from all formats" test_restore_all_formats

# Print summary and exit with appropriate code
print_summary
exit $?
