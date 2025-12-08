# dbctl Test Suite

Comprehensive test suite for the dbctl MySQL backup tool.

## Overview

This test suite validates all features of the dbctl script including:
- Database dumps (schema, table, instance)
- Restore operations
- Backup validation in ephemeral Docker containers
- Point-in-Time Recovery (PITR)
- Multiple compression formats (zstd, gzip, none)
- Dry-run mode
- Retention policies
- Logging and auditing

## Prerequisites

Ensure you have the following tools installed:
- Docker
- MySQL client tools (mysql, mysqladmin)
- MySQL Shell (mysqlsh) 8.4.7 LTS or later (required for checksum support)
- tar
- zstd
- gzip
- jq
- curl
- bash 4.0+

## Quick Start

Run all tests:
```bash
cd tests
./run_tests.sh
```

This will:
1. Spin up an ephemeral MySQL 8.0.41 Docker container
2. Seed it with the sakila sample database
3. Run all test suites
4. Clean up the environment

## Test Environment

The test environment consists of:
- **MySQL Version**: 8.0.41
- **Container**: `dbctl_test_mysql`
- **Port**: 33060
- **Database**: sakila (from the MySQL test database repository)
- **Root Password**: test_password

### Sakila Database

The test environment uses the sakila sample database which includes:
- Multiple tables (actor, film, customer, etc.)
- Foreign key relationships
- Views
- Stored procedures

Data is loaded from:
- Schema: https://raw.githubusercontent.com/datacharmer/test_db/refs/heads/master/sakila/sakila-mv-schema.sql
- Data: https://raw.githubusercontent.com/datacharmer/test_db/refs/heads/master/sakila/sakila-mv-data.sql

## Test Suites

### 1. Dump Tests (`test_dump.sh`)
Tests database dump functionality:
- Schema dumps
- Table dumps
- Verbose mode
- Log file creation
- Unique timestamped backups
- Non-unique backups (overwrite)

### 2. Restore Tests (`test_restore.sh`)
Tests restore functionality:
- Basic restore from backup
- Restore with verbose mode
- local_infile management

### 3. Validate Tests (`test_validate.sh`)
Tests backup validation in ephemeral containers:
- Validation in Docker container
- Verbose output
- Audit logging
- Invalid archive handling

### 4. PITR Tests (`test_pitr.sh`)
Tests Point-in-Time Recovery:
- PITR dry-run mode
- Binlog directory validation
- Archive file validation
- Command structure verification

### 5. Compression Tests (`test_compression.sh`)
Tests different compression formats:
- zstd compression
- gzip compression
- No compression (tar only)
- Compression levels
- Restore from all formats

### 6. Miscellaneous Tests (`test_misc.sh`)
Tests additional features:
- Dry-run mode (dump, restore, validate)
- Retention policy
- List mode
- Help mode
- Config file loading
- Version information

## Usage

### Run All Tests
```bash
./run_tests.sh
```

### Run Specific Test Suites
```bash
./run_tests.sh dump restore         # Only dump and restore tests
./run_tests.sh compression          # Only compression tests
```

### Options

**Skip Setup** (use existing environment):
```bash
./run_tests.sh --no-setup
```

**Skip Teardown** (keep environment running):
```bash
./run_tests.sh --no-teardown
```

**Preserve Test Data**:
```bash
./run_tests.sh --preserve-data
```

**Combine Options**:
```bash
./run_tests.sh --no-teardown --preserve-data dump
```

### Manual Setup/Teardown

Setup environment manually:
```bash
./setup.sh
```

Teardown environment:
```bash
./teardown.sh
```

Preserve test data during teardown:
```bash
PRESERVE_TEST_DATA=true ./teardown.sh
```

## Test Data Locations

When tests run, data is stored in:
- **Backups**: `/tmp/dbctl_test_backups/`
- **Logs**: `/tmp/dbctl_test_logs/`
- **Config**: `/tmp/dbctl_test_config/`

## Environment Variables

The following variables are set during test execution:
- `TEST_MYSQL_HOST`: MySQL host (127.0.0.1)
- `TEST_MYSQL_PORT`: MySQL port (33060)
- `TEST_MYSQL_USER`: MySQL user (root)
- `TEST_MYSQL_PASSWORD`: MySQL password
- `TEST_CONTAINER_NAME`: Docker container name
- `TEST_BACKUP_DIR`: Backup directory
- `TEST_LOG_DIR`: Log directory
- `TEST_CONFIG_DIR`: Config directory
- `TEST_CONFIG_FILE`: dbctl config file path
- `TEST_MYCNF_FILE`: MySQL .my.cnf file path
- `DBCTL_SCRIPT`: Path to dbctl script

## Manual Testing

After running `./setup.sh`, you can manually test dbctl:

```bash
# Source test variables
source /tmp/dbctl_test_config/test_vars.sh

# Connect to test MySQL
mysql -h127.0.0.1 -P33060 -uroot -ptest_password

# Run dbctl commands
ENV=test bash ../dbctl -f "$TEST_CONFIG_FILE" dump
ENV=test bash ../dbctl -f "$TEST_CONFIG_FILE" validate /tmp/dbctl_test_backups/test-*.tar.zst
```

## Troubleshooting

### Tests Fail to Connect to MySQL
```bash
# Check if container is running
docker ps | grep dbctl_test_mysql

# Check logs
docker logs dbctl_test_mysql

# Manually test connection
mysql -h127.0.0.1 -P33060 -uroot -ptest_password
```

### Container Already Exists
```bash
# Remove existing container
docker stop dbctl_test_mysql
docker rm dbctl_test_mysql

# Or run teardown
./teardown.sh
```

### Port Conflict
Edit `setup.sh` and change `MYSQL_PORT` to an available port.

### Missing Tools
Install required tools:
```bash
# Ubuntu/Debian
sudo apt-get install mysql-client docker.io zstd jq curl

# macOS
brew install mysql-client docker zstd jq

# MySQL Shell (8.4.7 LTS or later recommended)
# Download from: https://dev.mysql.com/downloads/shell/
# wget https://dev.mysql.com/get/Downloads/MySQL-Shell/mysql-shell_8.4.7-1ubuntu22.04_amd64.deb
# sudo dpkg -i mysql-shell_8.4.7-1ubuntu22.04_amd64.deb
```

## Continuous Integration

To run tests in CI environments:

```bash
#!/bin/bash
set -e

# Ensure Docker is available
docker --version

# Run tests
cd tests
./run_tests.sh

# Exit with test result
exit $?
```

## Test Output

Tests produce colored output:
- **Blue**: Informational messages
- **Green**: Passed tests
- **Red**: Failed tests
- **Yellow**: Warnings

Example output:
```
[INFO] Running: test_dump
[PASS] Schema dump
[PASS] Table dump
[PASS] Dump with verbose mode
[FAIL] Dump creates log file

Test Summary
Total:  4
Passed: 3
Failed: 1
```

## Contributing

When adding new tests:

1. Create test functions in the appropriate test file
2. Use assertion helpers from `helpers.sh`
3. Follow the naming convention: `test_feature_description`
4. Add the test to the test file using `run_test`
5. Update this README if adding new test suites

## License

Same as dbctl - see main project LICENSE.
