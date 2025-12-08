# AGENTS.md - Context for Future AI Agents and Developers

## 1. Project Overview

**dbctl** is a robust MySQL backup, restore, and validation tool written in Bash. It provides enterprise-grade database management capabilities with a focus on reliability, clean logging, and comprehensive testing.

### Main Components
- **dbctl** - Main Bash script for database operations
- **Test Suite** - Comprehensive test infrastructure with 30 tests across 6 suites

### Key Features
- **dump** - Create MySQL backups (schema, table, or instance dumps)
- **restore** - Restore from backup archives
- **validate** - Verify backups in ephemeral Docker containers
- **pitr** - Point-in-Time Recovery using binary logs
- **Compression** - Support for zstd, gzip, or uncompressed archives
- **Retention** - Automatic cleanup of old backups
- **Audit Logging** - JSON-formatted audit trails

---

## 2. Architecture

### Main Script (`/home/jbolus/dbctl/dbctl`)

**Current Version**: v2.0.0

#### Core Components

**Logging System** (Lines 30-59)
- Structured logging with format: `[timestamp] [LEVEL] [tag] message`
- Tags: `start`, `ok`, `job`, `archive`, `integrity`, `audit`, `log`, `end`, `debug`
- Functions: `log()`, `info()`, `info_tag()`, `error()`, `ok_tag()`, `debug()`, `audit()`
- Clean output suitable for production use
- Verbose levels: `-v` (basic), `-vv` (debug with command echoing)

**Configuration System**
- Environment files (.env) for configuration
- Credential types:
  - `loginpath` - Secure, uses mysql_config_editor (preferred)
  - `plaintext` - Direct username/password in config
- Config variables: `ENV`, `CRED_TYPE`, `STORAGE_PATH`, `LOG_DIR`, `COMPRESSION_ALGO`, etc.

**MySQL Shell Integration**
- Uses `mysqlsh` as the dump/restore driver
- Leverages MySQL Shell's util.dumpSchemas(), util.dumpTables(), util.loadDump()
- Handles local_infile permissions automatically

**Compression Support**
- `zstd` - Fast compression with good ratio (default)
- `gzip` - Widely compatible
- `none` - Uncompressed tar archives
- Configurable compression levels (1-9)

**Validation System**
- Spins up ephemeral Docker containers
- Restores backup to validate integrity
- Automatic cleanup of validation containers (prefix: `val_*`)

#### Key Functions

- **preflight_check()** (Lines 115-132) - Validates prerequisites and database connectivity
- **do_dump()** (Lines 240-261) - Executes backup operations
- **do_restore()** (Lines 270-310) - Restores from backup archives
- **do_validate()** (Lines 320-380) - Validates backups in isolated environment
- **retention_apply()** - Cleans up old backups based on RETENTION_DAYS
- **set_local_infile()** - Manages local_infile MySQL setting

### Test Suite (`/home/jbolus/dbctl/tests/`)

#### Test Suites (30 total tests)
1. **test_dump.sh** - 6 tests for dump functionality
2. **test_restore.sh** - 3 tests for restore operations
3. **test_validate.sh** - 4 tests for validation
4. **test_pitr.sh** - 4 tests for Point-in-Time Recovery
5. **test_compression.sh** - 5 tests for compression formats
6. **test_misc.sh** - 8 tests for dry-run, retention, help, etc.

#### Infrastructure Files
- **run_tests.sh** - Orchestrates all test suites, provides final summary
- **setup.sh** - Creates Docker test environment with sakila database
- **teardown.sh** - Cleans up test environment
- **helpers.sh** - Test framework with assertions and result tracking

#### Result Tracking System
- Each test suite runs as a separate bash process
- Results written to JSON files in `/tmp/dbctl_test_results/`
- JSON format:
  ```json
  {
    "suite": "test_dump",
    "total": 6,
    "passed": 6,
    "failed": 0,
    "failed_tests": []
  }
  ```
- Final summary aggregates all results into formatted table

---

## 3. Key Design Decisions

### Logging Format

**Rationale**: Clean, structured output suitable for both human reading and log parsing.

**Implementation**:
```bash
[2025-12-08 00:01:05] [INFO] [start] dbctrl v2.0.0 running on host: NZXT-H1-V2 | user: jbolus | pid: 230140
[2025-12-08 00:01:05] [INFO] [ok] preflight-check: prerequisites: ✓
[2025-12-08 00:01:05] [INFO] [job] instance-dump: starting dump (driver=mysqlsh)
[2025-12-08 00:01:15] [INFO] [archive] wrote → /tmp/backups/backup.tar.zst
[2025-12-08 00:01:15] [INFO] [integrity] SHA256: 644b14ebebf0a1b302eb1932ce23a327...
[2025-12-08 00:01:19] [INFO] [audit] {"event":"validation_success","file":"backup.tar.gz","status":"valid"}
[2025-12-08 00:01:19] [INFO] [end] dbctrl completed in 14s, exit: 0
```

**Benefits**:
- Consistent timestamp format
- Clear log levels (INFO, ERROR)
- Semantic tags for filtering
- No verbose debug clutter in production

### Test Infrastructure

**Challenge**: Test suites run as separate bash processes, so global variables don't persist.

**Solution**: JSON-based inter-process communication
- Each suite writes results to `/tmp/dbctl_test_results/${suite}.json`
- `print_final_summary()` reads all JSON files and aggregates results
- Clean separation between individual suite summaries and final consolidated report

**Benefits**:
- Suite isolation prevents cascading failures
- Parallel test execution possible (future enhancement)
- Results preserved for debugging on failure
- Clean, formatted final summary with checkmarks (✓) and X marks (✗)

### Credential Management

**Preference Order**:
1. **mysql_config_editor login paths** (most secure)
   - No passwords in config files
   - Encrypted credential storage
   - Test environment uses `dbctl_test` login path
2. **Plaintext credentials** (fallback)
   - Direct username/password in config
   - Convenient for development, but less secure

**Implementation**: Auto-detection in mysql_test() helper function

---

## 4. File Organization

```
/home/jbolus/dbctl/
├── dbctl                      # Main script (v2.0.0)
├── README.md                  # User documentation
├── .claude/
│   └── AGENTS.md              # This file - AI agent context
└── tests/
    ├── run_tests.sh           # Test orchestrator (calls print_final_summary)
    ├── setup.sh               # Creates Docker MySQL 8.0.41 test environment
    ├── teardown.sh            # Cleans up containers and test data
    ├── helpers.sh             # Test framework (assertions, result tracking)
    ├── test_dump.sh           # Dump functionality tests (6 tests)
    ├── test_restore.sh        # Restore functionality tests (3 tests)
    ├── test_validate.sh       # Validation tests (4 tests)
    ├── test_pitr.sh           # PITR tests (4 tests)
    ├── test_compression.sh    # Compression tests (5 tests)
    └── test_misc.sh           # Misc: dry-run, retention, help, etc (8 tests)
```

---

## 5. Testing Patterns

### Test Function Structure

```bash
test_feature_name() {
    info "Testing feature description..."

    # Setup - prepare test data
    local test_file="/tmp/test_data.txt"

    # Execute - run the command being tested
    bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" dump >/dev/null 2>&1 || return 1

    # Assert - verify expected results
    assert_file_exists "$backup_file" "Backup should exist" || return 1

    # Cleanup (if needed)
    rm -f "$test_file"

    return 0  # Success
}
```

### Running Tests

```bash
# In test suite file (e.g., test_dump.sh)
set_suite_name "test_dump"  # Set suite name for result tracking

run_test "Schema dump" test_dump_schema
run_test "Table dump" test_dump_table
run_test "Dump with verbose mode" test_dump_verbose

print_summary  # Writes JSON results and displays suite summary
```

### Assertion Library (helpers.sh lines 53-189)

- `assert_equals expected actual [msg]`
- `assert_not_equals not_expected actual [msg]`
- `assert_file_exists file [msg]`
- `assert_file_not_exists file [msg]`
- `assert_dir_exists dir [msg]`
- `assert_contains haystack needle [msg]`
- `assert_success "command" [msg]`
- `assert_failure "command" [msg]`
- `assert_mysql_table_exists host port user pass database table`
- `assert_mysql_row_count host port user pass database table expected_count`

**Usage Pattern**: All assertions return 0 on success, 1 on failure. Use `|| return 1` to fail test immediately.

---

## 6. Common Patterns

### Environment Variables for Configuration

Tests use environment variables to override config values:

```bash
DUMP_TYPE=schema \
SCHEMAS=sakila \
UNIQUE_PREFIX=test_feature \
COMPRESSION_ALGO=zstd \
bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" dump
```

**Common Variables**:
- `DUMP_TYPE` - schema, table, instance
- `SCHEMAS` - Space-separated schema names
- `TABLES` - Space-separated table names (schema.table format)
- `UNIQUE_PREFIX` - Prefix for backup filenames
- `COMPRESSION_ALGO` - zstd, gzip, none
- `COMPRESSION_LEVEL` - 1-9
- `RETENTION_DAYS` - Days to keep backups
- `UNIQUE` - true/false (add timestamp to filename)

### MySQL Test Helper

```bash
mysql_test -e "SELECT COUNT(*) FROM sakila.actor"
```

Automatically uses login path if available, falls back to credentials from test environment.

### Output Suppression

```bash
# Suppress output for tests that don't need to check it
bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" dump >/dev/null 2>&1 || return 1

# Capture output for tests that need to validate it
bash "$DBCTL_SCRIPT" -f "$TEST_CONFIG_FILE" -vv dump > "$output_file" 2>&1 || return 1
assert_contains "$(cat "$output_file")" "starting dump" "Should mention dump" || return 1
```

---

## 7. Important Gotchas

### 1. Quote File Paths with Spaces

**Wrong**: `cd /path/with spaces/directory`
**Right**: `cd "/path/with spaces/directory"`

Always use double quotes for paths, especially in bash commands.

### 2. Heredoc for JSON in print_summary()

When writing failed tests array to JSON, commas must be handled carefully:

```bash
local first=true
for test in "${FAILED_TESTS[@]}"; do
    if [[ "$first" == "true" ]]; then
        echo "    \"$test\"" >> "$result_file"
        first=false
    else
        echo "    ,\"$test\"" >> "$result_file"  # Note: comma prefix, not suffix
    fi
done
```

### 3. Test Suite Isolation

Each test suite is a **separate bash process**. This means:
- Global variables (TESTS_RUN, TESTS_PASSED, etc.) reset for each suite
- Suite-level state doesn't carry over
- Use JSON files for cross-suite communication

**Solution**: `set_suite_name()` at start of each suite, results written to JSON files.

### 4. Docker Container Cleanup

Validation creates ephemeral containers with `val_*` prefix. These should be cleaned up automatically, but test checks for this:

```bash
local container_count=$(docker ps -a --filter "name=val_" --format "{{.Names}}" | wc -l)
if [[ $container_count -gt 0 ]]; then
    warn "Validation containers should be cleaned up"
fi
```

### 5. local_infile Management

MySQL Shell requires `local_infile=ON` for restore operations. dbctl:
1. Saves current local_infile state
2. Enables local_infile
3. Performs restore
4. Restores previous local_infile state

Test verifies this happens correctly in test_restore_local_infile().

### 6. Test Dependencies

Some tests depend on artifacts from previous tests:
- `test_restore.sh` needs dump created by `test_dump.sh`
- Reference file: `/tmp/dbctl_test_dump_schema.txt` stores backup path

**Pattern**:
```bash
if [[ ! -f /tmp/dbctl_test_dump_schema.txt ]]; then
    error "No dump file reference found - run dump tests first"
    return 1
fi
local backup_file=$(cat /tmp/dbctl_test_dump_schema.txt)
```

---

## 8. Development Workflow

### Adding New Tests

1. **Choose appropriate test suite file** based on functionality
   - Dump operations → test_dump.sh
   - Restore operations → test_restore.sh
   - Validation → test_validate.sh
   - etc.

2. **Write test function** following naming convention:
   ```bash
   test_feature_description() {
       info "Testing feature description..."
       # test implementation
       return 0  # or return 1 on failure
   }
   ```

3. **Add run_test call** at bottom of file:
   ```bash
   run_test "Feature description" test_feature_description
   ```

4. **Run tests** to verify:
   ```bash
   cd /home/jbolus/dbctl/tests
   bash run_tests.sh
   ```

### Modifying Logging

**Tagged Log Entries**:
```bash
info_tag "job" "instance-dump: starting dump (driver=mysqlsh)"
ok_tag "preflight-check: prerequisites: ✓"
```

**Regular Log Entries**:
```bash
info "dump complete! - before compression: 15.86 KB in 0.19s"
```

**Debug Output** (only shown with -v or -vv):
```bash
debug "Connecting to MySQL at $MYSQL_HOST:$MYSQL_PORT"
```

**Audit Logs** (JSON format):
```bash
audit "{\"event\":\"validation_success\",\"file\":\"$backup_file\",\"status\":\"valid\"}"
```

### Adding New Commands

1. **Add mode case** in main script (around line 400):
   ```bash
   case "$MODE" in
       dump) do_dump ;;
       restore) do_restore ;;
       validate) do_validate ;;
       mynewcommand) do_mynewcommand ;;  # Add here
       *) usage; exit 1 ;;
   esac
   ```

2. **Implement function** following existing patterns:
   ```bash
   do_mynewcommand() {
       info_tag "job" "$ENV-mynewcommand: starting..."

       # Implementation

       ok_tag "$ENV-mynewcommand: completed successfully"
   }
   ```

3. **Add preflight checks** if needed
4. **Use structured logging** throughout
5. **Create corresponding test suite**: `tests/test_mynewcommand.sh`

---

## 9. Test Environment

### Setup Details

**Docker Container**:
- Name: `dbctl_test_mysql`
- Image: `mysql:8.0.41`
- Port: `33060` (host) → `3306` (container)
- Root password: `test_password`

**Sample Database**:
- Database: `sakila` (MySQL sample database)
- 23 tables (actor, film, customer, etc.)
- 200 rows in actor table
- 1000 rows in film table

**Test Directories**:
- `/tmp/dbctl_test_backups` - Backup storage
- `/tmp/dbctl_test_logs` - Log files
- `/tmp/dbctl_test_config` - Configuration files
- `/tmp/dbctl_test_results` - JSON result files (cleaned up on success)

### Configuration Files

**`/tmp/dbctl_test_config/test.env`** - Test configuration:
```bash
ENV=test
CRED_TYPE=loginpath
CRED_LOGIN_PATH=dbctl_test
MYSQL_HOST=127.0.0.1
MYSQL_PORT=33060
STORAGE_PATH=/tmp/dbctl_test_backups
LOG_DIR=/tmp/dbctl_test_logs
COMPRESSION_ALGO=gzip
THREADS=2
UNIQUE_PREFIX=test
```

**`/tmp/dbctl_test_config/test_vars.sh`** - Exported variables:
```bash
export TEST_MYSQL_HOST=127.0.0.1
export TEST_MYSQL_PORT=33060
export TEST_MYSQL_USER=root
export TEST_MYSQL_PASSWORD=test_password
export TEST_BACKUP_DIR=/tmp/dbctl_test_backups
export TEST_LOG_DIR=/tmp/dbctl_test_logs
export TEST_CONFIG_FILE=/tmp/dbctl_test_config/test.env
export DBCTL_SCRIPT=/home/jbolus/dbctl/dbctl
```

### Running Tests

```bash
cd /home/jbolus/dbctl/tests

# Run all tests
bash run_tests.sh

# Run specific test suite
bash run_tests.sh dump

# Run without setup (if environment already exists)
bash run_tests.sh --no-setup

# Run without teardown (preserve environment for debugging)
bash run_tests.sh --no-teardown

# Preserve test data
bash run_tests.sh --preserve-data
```

---

## 10. Critical Files and Line References

### dbctl script (`/home/jbolus/dbctl/dbctl`)

- **Lines 1-29**: Shebang, version, prerequisites
- **Lines 30-59**: Logging functions (log, info, info_tag, error, ok_tag, debug, audit, log_startup, log_end)
- **Lines 60-114**: Configuration loading, variable initialization
- **Lines 115-132**: preflight_check() - Validates prerequisites and DB connectivity
- **Lines 133-180**: Helper functions (retention_apply, set_local_infile, create_archive, extract_archive)
- **Lines 181-239**: get_backup_metadata() and related functions
- **Lines 240-261**: do_dump() - Main dump function with structured logging
- **Lines 262-269**: Dump execution flow
- **Lines 270-310**: do_restore() - Main restore function
- **Lines 311-319**: Restore execution flow
- **Lines 320-380**: do_validate() - Validation in ephemeral containers
- **Lines 381-400**: do_pitr() - Point-in-Time Recovery
- **Lines 401-450**: Main execution (argument parsing, mode handling)

### helpers.sh (`/home/jbolus/dbctl/tests/helpers.sh`)

- **Lines 1-10**: Color definitions
- **Lines 11-21**: Global test tracking variables (TESTS_RUN, TESTS_PASSED, TESTS_FAILED, FAILED_TESTS, CURRENT_SUITE_NAME, SUITE_RESULTS_DIR)
- **Lines 23-51**: Helper functions (mysql_test, print_color, info, success, error, warn)
- **Lines 53-189**: Assertion library (assert_equals, assert_contains, assert_file_exists, etc.)
- **Lines 191-199**: set_suite_name() - Sets suite name for result tracking
- **Lines 201-219**: run_test() - Test execution wrapper, increments counters
- **Lines 221-268**: print_summary() - Displays suite summary AND writes JSON results
- **Lines 270-346**: print_final_summary() - Consolidated table format for all suites
- **Lines 348-450**: Utility functions (wait_for_mysql, check_archive_integrity, check_mysqlsh_dump)
- **Lines 452-458**: Function exports

### run_tests.sh (`/home/jbolus/dbctl/tests/run_tests.sh`)

- **Lines 1-13**: Setup, configuration variables
- **Lines 15-22**: TEST_SUITES array
- **Lines 24-27**: Results directory initialization (creates /tmp/dbctl_test_results)
- **Lines 29-44**: Utility functions (print_banner, run_setup, run_teardown)
- **Lines 46-68**: run_test_suite() - Runs individual test suite, passes CURRENT_SUITE_NAME
- **Lines 70-97**: show_usage() - Help message
- **Lines 99-187**: main() - Orchestrates test execution
- **Lines 156-168**: Test suite execution loop
- **Lines 170-177**: Final summary call - print_final_summary() with cleanup logic
- **Lines 179-186**: Teardown and exit handling

---

## 11. Version History Context

### v2.0.0 Changes

**Logging Refactor**:
- Changed from verbose debug output to clean structured logging
- Introduced semantic tags: [start], [ok], [job], [archive], [integrity], [audit], [log], [end]
- Removed unnecessary debug statements that cluttered production logs
- Format: `[timestamp] [LEVEL] [tag] message`

**Test Infrastructure Enhancement**:
- Added suite-level result tracking via JSON files
- Implemented `print_final_summary()` with formatted table output
- Checkmarks (✓) for passing suites, X marks (✗) for failures
- Lists specific failed tests when failures occur
- Backward compatible - individual suite summaries still work

**Output Cleanup**:
- Removed chatty "Setting local_infile..." messages
- Removed redundant retention policy debug output
- Clean, production-ready log output by default
- Debug details available with -vv flag

**Testing Improvements**:
- Updated all test assertions to match new log format
- 30/30 tests passing
- Final summary shows all suites at a glance

---

## 12. Dependencies

### Runtime Dependencies

**Required**:
- `bash` (v4.0+)
- `mysql` / `mysql_config_editor`
- `mysqlsh` (MySQL Shell 8.0+)
- `tar`
- `gzip`
- `docker` (for validate command)

**Optional**:
- `zstd` (for zstd compression)

### Test Environment Dependencies

All runtime dependencies plus:
- Docker for ephemeral validation containers
- `curl` or `wget` for downloading sakila database
- Sufficient disk space in /tmp for test backups

### Installation

```bash
# On Debian/Ubuntu
sudo apt-get update
sudo apt-get install -y mysql-client mysql-shell docker.io gzip zstd

# On RedHat/CentOS
sudo yum install -y mysql mysql-shell docker gzip zstd
```

---

## 13. Common Tasks Reference

### Create a Backup

```bash
# Schema backup
DUMP_TYPE=schema SCHEMAS="mydb" bash dbctl -f /path/to/config.env dump

# Table backup
DUMP_TYPE=table TABLES="mydb.users mydb.orders" bash dbctl -f /path/to/config.env dump

# With specific compression
DUMP_TYPE=schema SCHEMAS="mydb" COMPRESSION_ALGO=zstd COMPRESSION_LEVEL=9 \
    bash dbctl -f /path/to/config.env dump
```

### Restore from Backup

```bash
bash dbctl -f /path/to/config.env restore /path/to/backup.tar.zst
```

### Validate a Backup

```bash
bash dbctl -f /path/to/config.env validate /path/to/backup.tar.zst
```

### Dry-Run Mode

```bash
bash dbctl -f /path/to/config.env --dry-run dump
bash dbctl -f /path/to/config.env --dry-run restore /path/to/backup.tar.zst
```

### Verbose Output

```bash
# Basic verbose
bash dbctl -f /path/to/config.env -v dump

# Debug mode (shows all commands)
bash dbctl -f /path/to/config.env -vv dump
```

---

## 14. Troubleshooting

### Tests Failing After Logging Changes

If you modify logging output, update test assertions to match:

```bash
# In test files, update assert_contains calls
assert_contains "$(cat "$output_file")" "new log message" "Should contain new message" || return 1
```

### JSON Parsing Issues

The test infrastructure uses simple grep/sed for JSON parsing to avoid jq dependency:

```bash
local suite_total=$(grep '"total"' "$result_file" | sed 's/[^0-9]*//g')
```

If JSON format changes, update parsing logic in print_final_summary().

### Test Suite Isolation Issues

Remember: each test suite is a separate process. If you need to share data:
1. Write to temporary files (e.g., /tmp/dbctl_test_dump_schema.txt)
2. Use JSON files in SUITE_RESULTS_DIR
3. Export via test_vars.sh

### Container Cleanup Problems

If validation containers aren't being cleaned up:

```bash
# Manually clean up
docker ps -a --filter "name=val_" --format "{{.Names}}" | xargs docker rm -f

# Check cleanup logic in do_validate()
```

---

## 15. Future Enhancement Ideas

- **Parallel Test Execution**: Since suites are isolated, could run in parallel
- **Incremental Backups**: Use mysqlsh --incremental option
- **Cloud Storage**: Add S3/GCS upload after backup
- **Encryption**: Add GPG encryption for archives
- **Metrics**: Export backup duration, size metrics to monitoring system
- **Notification**: Email/Slack notifications on backup failure
- **Scheduling**: Add cron wrapper script
- **Monitoring**: Health check endpoint for backup status

---

## 16. Contact and Resources

For questions, issues, or contributions:
- Project location: `/home/jbolus/dbctl/`
- Test documentation: Run `bash run_tests.sh --help`
- MySQL Shell docs: https://dev.mysql.com/doc/mysql-shell/8.0/en/

---

**Last Updated**: 2025-12-08
**dbctl Version**: 2.0.0
**Test Suite**: 30 tests across 6 suites (100% passing)
