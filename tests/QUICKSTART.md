# Quick Start Guide

Get started with the dbctl test suite in 5 minutes.

## Prerequisites Check

```bash
# Check if you have all required tools
command -v docker && echo "✓ Docker" || echo "✗ Docker - INSTALL REQUIRED"
command -v mysql && echo "✓ MySQL Client" || echo "✗ MySQL Client - INSTALL REQUIRED"
command -v mysqlsh && echo "✓ MySQL Shell" || echo "✗ MySQL Shell - INSTALL REQUIRED"
command -v tar && echo "✓ tar" || echo "✗ tar - INSTALL REQUIRED"
command -v zstd && echo "✓ zstd" || echo "✗ zstd - INSTALL REQUIRED"
command -v jq && echo "✓ jq" || echo "✗ jq - INSTALL REQUIRED"
command -v curl && echo "✓ curl" || echo "✗ curl - INSTALL REQUIRED"
```

## Run All Tests (Fully Automated)

```bash
cd tests
./run_tests.sh
```

That's it! The test runner will:
1. Pull MySQL 8.0.41 Docker image
2. Start a container on port 33060
3. Download and load the sakila database
4. Run all test suites (~40+ tests)
5. Clean up everything

Expected runtime: 5-10 minutes

## Run Specific Tests

```bash
# Only test dump functionality
./run_tests.sh dump

# Test dump and restore
./run_tests.sh dump restore

# Test compression formats
./run_tests.sh compression
```

## Keep Environment Running

Useful for debugging or manual testing:

```bash
# Run tests but keep MySQL container running
./run_tests.sh --no-teardown

# Connect to the test database
mysql -h127.0.0.1 -P33060 -uroot -ptest_password sakila

# When done, cleanup manually
./teardown.sh
```

## Manual Setup for Development

```bash
# 1. Setup environment only
./setup.sh

# 2. Source test variables
source /tmp/dbctl_test_config/test_vars.sh

# 3. Run dbctl commands manually
ENV=test bash ../dbctl -f "$TEST_CONFIG_FILE" dump
ENV=test bash ../dbctl -f "$TEST_CONFIG_FILE" restore /tmp/dbctl_test_backups/test-*.tar.zst

# 4. Run individual test files
./test_dump.sh

# 5. Cleanup when done
./teardown.sh
```

## Understanding Test Output

```
[INFO] Setting up test environment...
[PASS] All required tools are available
[PASS] Test directories created
[PASS] MySQL container started (port: 33060)
[PASS] MySQL is ready

========================================
  Running: test_dump
========================================

[INFO] Running: Schema dump
[PASS] Schema dump
[INFO] Running: Table dump
[PASS] Table dump
[INFO] Running: Dump with verbose mode
[PASS] Dump with verbose mode

Test Summary
Total:  40
Passed: 40
Failed: 0

All tests passed!
```

## Common Issues

### Port 33060 Already in Use
Edit `setup.sh` and change `MYSQL_PORT="33061"` (or any available port).

### Docker Permission Denied
```bash
# Add user to docker group
sudo usermod -aG docker $USER
# Log out and back in
```

### MySQL Shell Not Found
**Required: MySQL Shell 8.4.7 LTS or later** (for checksum support)

Download from: https://dev.mysql.com/downloads/shell/

Or install via package manager:
```bash
# Ubuntu/Debian (8.4.7 LTS)
wget https://dev.mysql.com/get/Downloads/MySQL-Shell/mysql-shell_8.4.7-1ubuntu22.04_amd64.deb
sudo dpkg -i mysql-shell_8.4.7-1ubuntu22.04_amd64.deb

# macOS
brew install mysql-shell
```

## Test Coverage

The test suite covers:
- ✓ Schema dumps
- ✓ Table dumps
- ✓ Full instance dumps
- ✓ Restore operations
- ✓ Backup validation in ephemeral Docker containers
- ✓ Point-in-Time Recovery (PITR)
- ✓ zstd compression
- ✓ gzip compression
- ✓ No compression (tar)
- ✓ Compression levels
- ✓ Dry-run mode
- ✓ Retention policies
- ✓ Logging and auditing
- ✓ Verbose output
- ✓ Config file loading
- ✓ Error handling

## Next Steps

- Read [README.md](README.md) for detailed documentation
- Add your own tests by editing test files
- Run tests in CI/CD pipeline
- Use `--preserve-data` to inspect test artifacts

## Getting Help

```bash
# Show test runner help
./run_tests.sh --help

# Show dbctl help
../dbctl --help
```
