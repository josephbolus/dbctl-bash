#!/usr/bin/env bash
# Test environment teardown

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/helpers.sh"

# Try to load test vars if they exist
TEST_VARS_FILE="/tmp/dbctl_test_config/test_vars.sh"
if [[ -f "$TEST_VARS_FILE" ]]; then
    source "$TEST_VARS_FILE"
else
    # Fallback to defaults
    TEST_CONTAINER_NAME="dbctl_test_mysql"
    TEST_BACKUP_DIR="/tmp/dbctl_test_backups"
    TEST_LOG_DIR="/tmp/dbctl_test_logs"
    TEST_CONFIG_DIR="/tmp/dbctl_test_config"
fi

teardown_test_environment() {
    info "Tearing down test environment..."

    # Stop and remove container
    if docker ps -a --format '{{.Names}}' | grep -q "^${TEST_CONTAINER_NAME}$"; then
        info "Stopping MySQL container..."
        docker stop "$TEST_CONTAINER_NAME" &>/dev/null || true
        docker rm "$TEST_CONTAINER_NAME" &>/dev/null || true
        success "Container removed"
    else
        info "No container to remove"
    fi

    # Clean up test directories (optional - comment out to preserve for debugging)
    if [[ "${PRESERVE_TEST_DATA:-false}" != "true" ]]; then
        info "Cleaning up test directories..."
        rm -rf "$TEST_BACKUP_DIR" 2>/dev/null || true
        rm -rf "$TEST_LOG_DIR" 2>/dev/null || true
        rm -rf "$TEST_CONFIG_DIR" 2>/dev/null || true
        rm -f /tmp/sakila-schema.sql /tmp/sakila-data.sql 2>/dev/null || true
        success "Test directories cleaned"
    else
        warn "Preserving test data (PRESERVE_TEST_DATA=true)"
        info "Backup dir: $TEST_BACKUP_DIR"
        info "Log dir: $TEST_LOG_DIR"
        info "Config dir: $TEST_CONFIG_DIR"
    fi

    # Clean up temporary dbctl files
    cleanup_test_files "dbctrl_*"

    success "Test environment teardown complete!"
}

# Run teardown
teardown_test_environment
