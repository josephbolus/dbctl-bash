# dbctl Test Guide

This document provides standalone commands for manually running the dbctl test suite.

## Quick Start

```bash
cd /home/jbolus/dbctl/tests
bash run_tests.sh
```

## Prerequisites

Required tools:
- bash
- docker
- mysql (client)
- mysqlsh (MySQL Shell)
- tar
- gzip/zstd (compression utilities)

Check prerequisites:
```bash
cd /home/jbolus/dbctl/tests
bash setup.sh
```

## Test Environment

### Setup Test Environment

```bash
cd /home/jbolus/dbctl/tests
bash setup.sh
```

This will:
- Start a MySQL 8.0.41 Docker container on port 33060
- Load the Sakila sample database
- Create test configuration files in `/tmp/dbctl_test_config/`
- Set up MySQL login path

### Load Test Variables

```bash
source /tmp/dbctl_test_config/test_vars.sh
```

### Teardown Test Environment

```bash
cd /home/jbolus/dbctl/tests
bash teardown.sh
```

## Running Individual Test Suites

### Run All Tests

```bash
cd /home/jbolus/dbctl/tests
bash run_tests.sh
```

### Run Specific Test Suite

```bash
cd /home/jbolus/dbctl/tests

# Run only dump tests
bash run_tests.sh dump

# Run only restore tests
bash run_tests.sh restore

# Run only validate tests
bash run_tests.sh validate

# Run only PITR tests
bash run_tests.sh pitr

# Run only compression tests
bash run_tests.sh compression

# Run only misc tests
bash run_tests.sh misc

# Run multiple specific suites
bash run_tests.sh dump restore validate
```

### Run Test Suite Directly (Manual)

```bash
cd /home/jbolus/dbctl/tests

# Setup first
bash setup.sh
source /tmp/dbctl_test_config/test_vars.sh

# Run individual test file
bash test_dump.sh
bash test_restore.sh
bash test_validate.sh
bash test_pitr.sh
bash test_compression.sh
bash test_misc.sh

# Teardown when done
bash teardown.sh
```

## Test Suite Details

### test_dump.sh (7 tests)
Tests database dump functionality:
- Schema dump
- Table dump
- Verbose mode
- Log file creation
- Unique timestamps
- Non-unique (overwrite) mode
- SHA256 sidecar file creation

```bash
cd /home/jbolus/dbctl/tests
bash setup.sh
source /tmp/dbctl_test_config/test_vars.sh
bash test_dump.sh
bash teardown.sh
```

### test_restore.sh (5 tests)
Tests database restore functionality:
- Basic restore
- Verbose mode
- local_infile management
- Integrity verification
- Corrupted backup detection

```bash
cd /home/jbolus/dbctl/tests
bash setup.sh
source /tmp/dbctl_test_config/test_vars.sh
bash test_dump.sh  # Creates backup for restore tests
bash test_restore.sh
bash teardown.sh
```

### test_validate.sh (5 tests)
Tests backup validation in ephemeral containers:
- Validate in ephemeral container
- Verbose output
- Audit log creation
- Invalid archive detection
- Integrity verification

```bash
cd /home/jbolus/dbctl/tests
bash setup.sh
source /tmp/dbctl_test_config/test_vars.sh
bash test_dump.sh  # Creates backup for validation
bash test_validate.sh
bash teardown.sh
```

### test_pitr.sh (4 tests)
Tests Point-in-Time Recovery functionality:
- Dry-run mode
- Requires binlog directory
- Requires archive file
- Command structure validation

```bash
cd /home/jbolus/dbctl/tests
bash setup.sh
source /tmp/dbctl_test_config/test_vars.sh
bash test_pitr.sh
bash teardown.sh
```

### test_compression.sh (5 tests)
Tests compression algorithms and levels:
- zstd compression
- gzip compression
- No compression
- Compression levels affect file size
- Restore from all formats

```bash
cd /home/jbolus/dbctl/tests
bash setup.sh
source /tmp/dbctl_test_config/test_vars.sh
bash test_compression.sh
bash teardown.sh
```

### test_misc.sh (8 tests)
Tests miscellaneous features:
- Dry-run mode (dump, restore, validate)
- Retention policy
- List mode
- Help mode
- Config file loading
- Version info logging

```bash
cd /home/jbolus/dbctl/tests
bash setup.sh
source /tmp/dbctl_test_config/test_vars.sh
bash test_dump.sh  # Creates backups for some misc tests
bash test_misc.sh
bash teardown.sh
```

## Advanced Test Options

### Skip Setup/Teardown

```bash
# Run tests without setup (assumes environment already running)
RUN_SETUP=false bash run_tests.sh

# Run tests without teardown (keeps environment running)
RUN_TEARDOWN=false bash run_tests.sh

# Both
RUN_SETUP=false RUN_TEARDOWN=false bash run_tests.sh
```

### Preserve Test Data

```bash
# Keep test data after completion
bash run_tests.sh --preserve-data

# Or with environment variable
PRESERVE_TEST_DATA=true bash run_tests.sh
```

### Combined Options

```bash
# Run specific tests, skip teardown, preserve data
bash run_tests.sh --no-teardown --preserve-data dump restore
```

## Manual Testing Commands

### Test Dump Operation

```bash
cd /home/jbolus/dbctl/tests
source /tmp/dbctl_test_config/test_vars.sh

# Schema dump
ENV=test DUMP_TYPE=schema SCHEMAS=sakila \
  bash ../dbctl -f /tmp/dbctl_test_config/test.env dump

# Check created files
ls -lh /tmp/dbctl_test_backups/

# Verify SHA256 sidecar file
cat /tmp/dbctl_test_backups/test-*.sha256
sha256sum /tmp/dbctl_test_backups/test-*.tar.gz
```

### Test Restore Operation

```bash
cd /home/jbolus/dbctl/tests
source /tmp/dbctl_test_config/test_vars.sh

# Get backup file
BACKUP_FILE=$(ls -t /tmp/dbctl_test_backups/test-*.tar.gz | head -1)

# Drop database
mysql --login-path=dbctl_test -e "DROP DATABASE IF EXISTS sakila"

# Restore
ENV=test bash ../dbctl -f /tmp/dbctl_test_config/test.env restore "$BACKUP_FILE"

# Verify
mysql --login-path=dbctl_test -e "SHOW DATABASES LIKE 'sakila'"
mysql --login-path=dbctl_test -e "SELECT COUNT(*) FROM sakila.actor"
```

### Test Validate Operation

```bash
cd /home/jbolus/dbctl/tests
source /tmp/dbctl_test_config/test_vars.sh

# Get backup file
BACKUP_FILE=$(ls -t /tmp/dbctl_test_backups/test-*.tar.gz | head -1)

# Validate
ENV=test bash ../dbctl -f /tmp/dbctl_test_config/test.env validate "$BACKUP_FILE"
```

### Test Integrity Verification

```bash
cd /home/jbolus/dbctl/tests
source /tmp/dbctl_test_config/test_vars.sh

# Create a backup with SHA256
ENV=test DUMP_TYPE=schema SCHEMAS=sakila \
  bash ../dbctl -f /tmp/dbctl_test_config/test.env dump

BACKUP_FILE=$(ls -t /tmp/dbctl_test_backups/test-*.tar.gz | head -1)

# Verify SHA256 file exists
ls -lh "${BACKUP_FILE}.sha256"

# Test integrity verification on restore
mysql --login-path=dbctl_test -e "DROP DATABASE IF EXISTS sakila"
ENV=test bash ../dbctl -f /tmp/dbctl_test_config/test.env restore "$BACKUP_FILE"

# Test with corrupted SHA256 (should fail)
echo "0000000000000000000000000000000000000000000000000000000000000000" > "${BACKUP_FILE}.sha256"
ENV=test bash ../dbctl -f /tmp/dbctl_test_config/test.env restore "$BACKUP_FILE" 2>&1 | grep -i "integrity"
```

### Test Retention Policy

```bash
cd /home/jbolus/dbctl/tests
source /tmp/dbctl_test_config/test_vars.sh

# Create old backup
OLD_BACKUP="/tmp/dbctl_test_backups/test-old.tar.gz"
echo "dummy" > "$OLD_BACKUP"
touch -d "30 days ago" "$OLD_BACKUP"

# Run dump with retention (should remove old backup)
ENV=test DUMP_TYPE=schema SCHEMAS=sakila RETENTION_DAYS=14 \
  bash ../dbctl -f /tmp/dbctl_test_config/test.env dump

# Check if old backup was removed
ls -lh /tmp/dbctl_test_backups/
```

## Debugging

### Enable Verbose Output

```bash
# Single verbose flag
bash ../dbctl -f /tmp/dbctl_test_config/test.env -v dump

# Double verbose (shows command execution)
bash ../dbctl -f /tmp/dbctl_test_config/test.env -vv dump
```

### Check Test Results

```bash
# View test result JSON files
cat /tmp/dbctl_test_results/*.json | jq .

# View specific suite results
cat /tmp/dbctl_test_results/test_dump.json | jq .
```

### View Test Logs

```bash
# View backup logs
ls -lh /tmp/dbctl_test_logs/
cat /tmp/dbctl_test_logs/backup_*.log
```

### Check MySQL Container

```bash
# Check if container is running
docker ps | grep dbctl_test_mysql

# Connect to MySQL
mysql --login-path=dbctl_test

# Or with explicit credentials
mysql -h127.0.0.1 -P33060 -uroot -ptest_password

# View databases
mysql --login-path=dbctl_test -e "SHOW DATABASES"

# Check sakila database
mysql --login-path=dbctl_test -e "SELECT COUNT(*) FROM sakila.actor"
```

### Debug Failed Tests

```bash
cd /home/jbolus/dbctl/tests
source /tmp/dbctl_test_config/test_vars.sh

# Run single test function (example)
source helpers.sh
set_suite_name "debug"

# Define and run a specific test function
test_dump_schema() {
    # ... test code ...
}
run_test "Schema dump" test_dump_schema
```

## Test Directories

- **Test scripts**: `/home/jbolus/dbctl/tests/`
- **Test config**: `/tmp/dbctl_test_config/`
- **Test backups**: `/tmp/dbctl_test_backups/`
- **Test logs**: `/tmp/dbctl_test_logs/`
- **Test results**: `/tmp/dbctl_test_results/`

## Cleanup

### Full Cleanup

```bash
cd /home/jbolus/dbctl/tests
bash teardown.sh

# Remove all test data
rm -rf /tmp/dbctl_test_*
```

### Partial Cleanup

```bash
# Remove only backups
rm -rf /tmp/dbctl_test_backups/*

# Remove only logs
rm -rf /tmp/dbctl_test_logs/*

# Remove only results
rm -rf /tmp/dbctl_test_results/*
```

## Expected Test Results

All tests passing:
```
========================================
  dbctl Test Suite - Final Results
========================================

Test Suite              Tests   Passed   Failed   Status
────────────────────────────────────────────────────────────────
test_dump                   7        7        0      ✓
test_restore                5        5        0      ✓
test_validate               5        5        0      ✓
test_pitr                   4        4        0      ✓
test_compression            5        5        0      ✓
test_misc                   8        8        0      ✓
────────────────────────────────────────────────────────────────
TOTAL                      34       34        0      ✓

All test suites passed! ✓
```

## Troubleshooting

### Port Already in Use

```bash
# Check what's using port 33060
lsof -i :33060

# Or use docker to check
docker ps -a | grep 33060

# Kill the container
docker stop dbctl_test_mysql
docker rm dbctl_test_mysql
```

### MySQL Not Ready

```bash
# Wait for MySQL to be ready
docker exec dbctl_test_mysql mysqladmin ping -h127.0.0.1 -P3306 -uroot -ptest_password

# Check MySQL logs
docker logs dbctl_test_mysql
```

### Missing Dependencies

```bash
# Check for required tools
command -v docker || echo "docker not found"
command -v mysql || echo "mysql not found"
command -v mysqlsh || echo "mysqlsh not found"
command -v tar || echo "tar not found"
command -v gzip || echo "gzip not found"
command -v zstd || echo "zstd not found"
```

### Permission Issues

```bash
# Make scripts executable
chmod +x /home/jbolus/dbctl/dbctl
chmod +x /home/jbolus/dbctl/tests/*.sh
```
