# dbctl

A robust MySQL backup, restore, and validation tool with enterprise-grade features and comprehensive testing.

## Features

- **Flexible Backup Options**
  - Schema dumps (entire databases)
  - Table dumps (specific tables)
  - Instance dumps (all databases)
  - Configurable via environment variables or config files

- **Multiple Compression Formats**
  - zstd (fast, excellent compression ratio)
  - gzip (widely compatible)
  - uncompressed tar archives
  - Adjustable compression levels (1-9)

- **Backup Validation**
  - Validate backups in isolated ephemeral Docker containers
  - Verify integrity without affecting production databases

- **Point-in-Time Recovery (PITR)**
  - Restore to specific point in time using binary logs
  - Combine full backups with incremental binary log replay

- **Secure Credential Management**
  - Supports MySQL login paths (encrypted credentials)
  - Falls back to plaintext credentials when needed

- **Automatic Retention**
  - Configurable retention policy
  - Automatic cleanup of old backups

- **Clean Structured Logging**
  - Timestamped, tagged log entries
  - JSON audit logs for compliance
  - Verbose modes for debugging

## Prerequisites

### Required

- bash (4.0+)
- MySQL client (`mysql`, `mysql_config_editor`)
- MySQL Shell (`mysqlsh`) 8.0+
- tar
- gzip

### Optional

- Docker (required for `validate` command)
- zstd (for zstd compression)

### Installation

**Debian/Ubuntu:**
```bash
sudo apt-get update
sudo apt-get install -y mysql-client mysql-shell docker.io gzip zstd
```

**RedHat/CentOS:**
```bash
sudo yum install -y mysql mysql-shell docker gzip zstd
```

**MySQL Shell:**
If not available in your package manager, download from:
https://dev.mysql.com/downloads/shell/

## Quick Start

### 1. Create a Configuration File

Create a config file (e.g., `production.env`):

```bash
# Environment identifier
ENV=production

# Credentials (using login path - recommended)
CRED_TYPE=loginpath
CRED_LOGIN_PATH=my_mysql_backup

# OR use plaintext credentials (less secure)
# CRED_TYPE=plaintext
# MYSQL_HOST=localhost
# MYSQL_PORT=3306
# MYSQL_USER=backup_user
# MYSQL_PASSWORD=secure_password

# Storage
STORAGE_PATH=/backups/mysql
LOG_DIR=/var/log/dbctl

# Compression
COMPRESSION_ALGO=zstd
COMPRESSION_LEVEL=3

# Backup naming
UNIQUE_PREFIX=prod_backup
UNIQUE=true

# Retention
RETENTION_DAYS=30

# Performance
THREADS=4
```

### 2. Set Up MySQL Login Path (Recommended)

For secure credential storage:

```bash
mysql_config_editor set --login-path=my_mysql_backup \
  --host=localhost \
  --port=3306 \
  --user=backup_user \
  --password
```

Enter your password when prompted. Credentials are encrypted and stored in `~/.mylogin.cnf`.

### 3. Create Your First Backup

**Schema backup (recommended for most use cases):**
```bash
DUMP_TYPE=schema SCHEMAS="mydb" ./dbctl -f production.env dump
```

**Table backup:**
```bash
DUMP_TYPE=table TABLES="mydb.users mydb.orders" ./dbctl -f production.env dump
```

**Instance backup (all databases):**
```bash
DUMP_TYPE=instance ./dbctl -f production.env dump
```

## Usage

### Command Syntax

```bash
./dbctl [OPTIONS] -f CONFIG_FILE MODE [ARGUMENTS]
```

### Options

- `-f CONFIG_FILE` - Path to configuration file (required)
- `-v` - Verbose mode (shows more details)
- `-vv` - Debug mode (shows all commands being executed)
- `--dry-run` - Show what would be done without executing
- `-h, --help` - Show help message

### Modes

#### dump

Create a backup of MySQL databases or tables.

**Examples:**

```bash
# Backup a single schema
DUMP_TYPE=schema SCHEMAS="mydb" ./dbctl -f config.env dump

# Backup multiple schemas
DUMP_TYPE=schema SCHEMAS="db1 db2 db3" ./dbctl -f config.env dump

# Backup specific tables
DUMP_TYPE=table TABLES="mydb.users mydb.orders mydb.products" ./dbctl -f config.env dump

# Backup with high compression
DUMP_TYPE=schema SCHEMAS="mydb" COMPRESSION_ALGO=zstd COMPRESSION_LEVEL=9 \
  ./dbctl -f config.env dump

# Backup without compression (faster)
DUMP_TYPE=schema SCHEMAS="mydb" COMPRESSION_ALGO=none ./dbctl -f config.env dump

# Dry-run to see what would happen
DUMP_TYPE=schema SCHEMAS="mydb" ./dbctl -f config.env --dry-run dump
```

**Environment Variables:**

- `DUMP_TYPE` - schema, table, or instance (required)
- `SCHEMAS` - Space-separated list of schema names (for schema dumps)
- `TABLES` - Space-separated list of table names in schema.table format (for table dumps)
- `UNIQUE_PREFIX` - Prefix for backup filename (overrides config)
- `COMPRESSION_ALGO` - zstd, gzip, or none (overrides config)
- `COMPRESSION_LEVEL` - 1-9 (overrides config)
- `RETENTION_DAYS` - Days to keep backups (overrides config)

#### restore

Restore from a backup archive.

**Examples:**

```bash
# Restore from backup
./dbctl -f config.env restore /backups/mysql/prod_backup-20251208-120000.tar.zst

# Restore with verbose output
./dbctl -f config.env -vv restore /backups/mysql/prod_backup-20251208-120000.tar.zst

# Dry-run restore (verify without executing)
./dbctl -f config.env --dry-run restore /backups/mysql/prod_backup-20251208-120000.tar.zst
```

**Notes:**
- Restore will automatically handle `local_infile` MySQL setting
- Supports all compression formats (zstd, gzip, tar)
- Database/tables are created if they don't exist

#### validate

Validate a backup by restoring it to an ephemeral Docker container.

**Examples:**

```bash
# Validate a backup
./dbctl -f config.env validate /backups/mysql/prod_backup-20251208-120000.tar.zst

# Validate with verbose output to see mysqlsh progress
./dbctl -f config.env -vv validate /backups/mysql/prod_backup-20251208-120000.tar.zst

# Dry-run validation
./dbctl -f config.env --dry-run validate /backups/mysql/prod_backup-20251208-120000.tar.zst
```

**Notes:**
- Requires Docker to be running
- Creates ephemeral container (automatically cleaned up)
- Verifies backup can be restored successfully
- Does not affect production databases

#### pitr

Point-in-Time Recovery - restore a backup and replay binary logs to a specific point.

**Examples:**

```bash
# Restore to specific point in time
./dbctl -f config.env pitr \
  /backups/mysql/prod_backup-20251208-120000.tar.zst \
  /binlogs/mysql-bin.000123 \
  --stop-datetime="2025-12-08 14:30:00"

# Dry-run PITR
./dbctl -f config.env --dry-run pitr \
  /backups/mysql/prod_backup-20251208-120000.tar.zst \
  /binlogs/mysql-bin.000123 \
  --stop-datetime="2025-12-08 14:30:00"
```

**Notes:**
- Requires binary logs to be available
- Restores full backup first, then replays binary logs
- Use `--stop-datetime` to specify recovery point

#### list

List available backups in the storage directory.

```bash
./dbctl -f config.env list
```

## Configuration Reference

### Required Settings

```bash
ENV=production                # Environment identifier
CRED_TYPE=loginpath          # Credential type: loginpath or plaintext
CRED_LOGIN_PATH=my_backup    # Login path name (if using loginpath)
STORAGE_PATH=/backups/mysql  # Where to store backups
LOG_DIR=/var/log/dbctl       # Where to store logs
```

### Optional Settings

```bash
# Compression
COMPRESSION_ALGO=zstd        # zstd, gzip, or none (default: zstd)
COMPRESSION_LEVEL=3          # 1-9, higher = better compression (default: 3)

# Backup naming
UNIQUE_PREFIX=backup         # Prefix for backup files (default: backup)
UNIQUE=true                  # Add timestamp to filename (default: true)

# Retention
RETENTION_DAYS=30            # Days to keep backups, 0 = keep all (default: 0)

# Performance
THREADS=4                    # Number of threads for dump/restore (default: 4)

# Validation
VALIDATION_MYSQL_IMAGE=mysql:8.0.41  # Docker image for validation (default: mysql:8.0.41)
```

### Plaintext Credentials (Alternative)

If not using login paths:

```bash
CRED_TYPE=plaintext
MYSQL_HOST=localhost
MYSQL_PORT=3306
MYSQL_USER=backup_user
MYSQL_PASSWORD=secure_password
```

**Warning:** Plaintext credentials are less secure. Use login paths when possible.

## Logging

dbctl produces clean, structured logs with the following format:

```
[2025-12-08 12:00:00] [INFO] [start] dbctrl v2.0.0 running on host: server01 | user: backup | pid: 12345
[2025-12-08 12:00:01] [INFO] [ok] preflight-check: prerequisites: ✓
[2025-12-08 12:00:01] [INFO] [job] production-dump: starting dump (driver=mysqlsh)
[2025-12-08 12:00:15] [INFO] dump complete! - before compression: 1.24 GB in 14.23s
[2025-12-08 12:00:45] [INFO] [archive] wrote → /backups/mysql/prod_backup-20251208-120000.tar.zst
[2025-12-08 12:00:45] [INFO] [integrity] SHA256: 644b14ebebf0a1b302eb1932ce23a327b5ab5c05...
[2025-12-08 12:00:45] [INFO] [ok] production-dump: wrote 1 file(s)
[2025-12-08 12:00:45] [INFO] [audit] {"event":"dump_success","schemas":["mydb"],"size":"856.3 MB"}
[2025-12-08 12:00:45] [INFO] [end] dbctrl completed in 45s, exit: 0
```

### Log Tags

- `[start]` - Process startup
- `[ok]` - Success checkpoint
- `[job]` - Job start
- `[archive]` - Archive created
- `[integrity]` - Checksum verification
- `[audit]` - JSON audit event
- `[log]` - Log file location
- `[end]` - Process completion
- `[debug]` - Debug information (only with -v or -vv)

### Log Files

Logs are written to `$LOG_DIR/backup_YYYY-MM-DD_HHMM.log`

## Testing

dbctl includes a comprehensive test suite with 30 tests across 6 suites.

### Running Tests

```bash
cd tests

# Run all tests
./run_tests.sh

# Run specific test suite
./run_tests.sh dump
./run_tests.sh restore
./run_tests.sh validate

# Run without setup (if environment already exists)
./run_tests.sh --no-setup

# Run without teardown (keep environment for debugging)
./run_tests.sh --no-teardown

# Preserve test data
./run_tests.sh --preserve-data
```

### Test Suites

- **test_dump** (6 tests) - Dump functionality, compression, unique naming
- **test_restore** (3 tests) - Restore operations, verbose mode, local_infile management
- **test_validate** (4 tests) - Validation in ephemeral containers
- **test_pitr** (4 tests) - Point-in-Time Recovery
- **test_compression** (5 tests) - Compression formats and levels
- **test_misc** (8 tests) - Dry-run mode, retention, help, config loading

### Test Environment

Tests use:
- Docker container running MySQL 8.0.41
- Sakila sample database (23 tables)
- Temporary directories in `/tmp/dbctl_test_*`

### Test Output

```
========================================
  dbctl Test Suite - Final Results
========================================

Test Suite              Tests   Passed   Failed   Status
────────────────────────────────────────────────────────────────
test_dump                   6        6        0      ✓
test_restore                3        3        0      ✓
test_validate               4        4        0      ✓
test_pitr                   4        4        0      ✓
test_compression            5        5        0      ✓
test_misc                   8        8        0      ✓
────────────────────────────────────────────────────────────────
TOTAL                      30       30        0      ✓

All test suites passed! ✓
```

## Best Practices

### Backup Strategy

1. **Schedule regular full backups**
   ```bash
   # Daily full backup at 2 AM
   0 2 * * * DUMP_TYPE=schema SCHEMAS="production_db" /usr/local/bin/dbctl -f /etc/dbctl/prod.env dump
   ```

2. **Enable binary logging** for PITR capability
   ```ini
   # my.cnf
   [mysqld]
   log_bin = /var/log/mysql/mysql-bin
   expire_logs_days = 7
   ```

3. **Validate backups regularly**
   ```bash
   # Weekly validation on Sundays
   0 3 * * 0 /usr/local/bin/dbctl -f /etc/dbctl/prod.env validate /backups/mysql/latest.tar.zst
   ```

4. **Monitor backup success**
   - Check log files for errors
   - Set up alerts for failed backups
   - Monitor disk space in backup directory

### Security

1. **Use login paths** instead of plaintext credentials
2. **Restrict file permissions** on config files:
   ```bash
   chmod 600 /etc/dbctl/prod.env
   ```
3. **Use dedicated backup user** with minimal privileges:
   ```sql
   CREATE USER 'backup_user'@'localhost' IDENTIFIED BY 'secure_password';
   GRANT SELECT, RELOAD, SHOW DATABASES, LOCK TABLES, REPLICATION CLIENT ON *.* TO 'backup_user'@'localhost';
   FLUSH PRIVILEGES;
   ```

### Performance

1. **Adjust thread count** based on CPU cores:
   ```bash
   THREADS=8  # For systems with 8+ cores
   ```

2. **Choose appropriate compression**:
   - `zstd` level 3 - Good balance (default)
   - `zstd` level 1 - Fastest, larger files
   - `zstd` level 9 - Slowest, smallest files
   - `gzip` - Good compatibility
   - `none` - Fastest, largest files

3. **Use table dumps** for large databases to backup in parallel

## Troubleshooting

### "mysql_config_editor: command not found"

Install MySQL client package or use plaintext credentials.

### "mysqlsh: command not found"

Install MySQL Shell from https://dev.mysql.com/downloads/shell/

### "Cannot connect to Docker daemon"

Ensure Docker is running:
```bash
sudo systemctl start docker
```

### Backup fails with "local_infile disabled"

dbctl handles this automatically during restore. If manual intervention needed:
```sql
SET GLOBAL local_infile=ON;
```

### Out of disk space

Check available space:
```bash
df -h /backups/mysql
```

Adjust retention policy or increase disk space.

### Restore is slow

- Increase THREADS setting
- Check disk I/O performance
- Consider using faster compression (level 1) or no compression

## Examples

### Automated Backup Script

```bash
#!/bin/bash
# /usr/local/bin/backup-mysql.sh

set -euo pipefail

CONFIG="/etc/dbctl/production.env"
DBCTL="/usr/local/bin/dbctl"
DATABASES="app_db users_db analytics_db"

# Backup each database
for db in $DATABASES; do
    echo "Backing up $db..."
    DUMP_TYPE=schema SCHEMAS="$db" "$DBCTL" -f "$CONFIG" dump

    if [ $? -eq 0 ]; then
        echo "✓ $db backup successful"
    else
        echo "✗ $db backup failed"
        exit 1
    fi
done

# Validate the most recent backup
LATEST=$(ls -t /backups/mysql/*.tar.zst | head -1)
echo "Validating $LATEST..."
"$DBCTL" -f "$CONFIG" validate "$LATEST"

echo "All backups completed successfully"
```

### Restore After Data Loss

```bash
#!/bin/bash
# Emergency restore procedure

CONFIG="/etc/dbctl/production.env"
DBCTL="/usr/local/bin/dbctl"
BACKUP="/backups/mysql/prod_backup-20251208-120000.tar.zst"

# 1. Stop application
systemctl stop myapp

# 2. Restore from backup
"$DBCTL" -f "$CONFIG" -vv restore "$BACKUP"

# 3. If PITR needed, replay binary logs
# "$DBCTL" -f "$CONFIG" pitr "$BACKUP" /binlogs/mysql-bin.000123 --stop-datetime="2025-12-08 14:30:00"

# 4. Verify data
mysql -e "SELECT COUNT(*) FROM production_db.users"

# 5. Start application
systemctl start myapp

echo "Restore complete"
```

## Version

**Current Version**: 2.0.0

### Changelog

#### v2.0.0 (2025-12-08)
- Refactored logging to structured format with semantic tags
- Added final test summary with formatted table output
- Removed verbose debug statements for cleaner production output
- Enhanced test infrastructure with JSON-based result tracking
- All 30 tests passing

## License

[Add your license here]

## Contributing

[Add contribution guidelines here]

## Support

For issues, questions, or feature requests, please [add contact information or issue tracker URL].

## Additional Resources

- [MySQL Shell Documentation](https://dev.mysql.com/doc/mysql-shell/8.0/en/)
- [MySQL Backup and Recovery](https://dev.mysql.com/doc/refman/8.0/en/backup-and-recovery.html)
- [MySQL Binary Log](https://dev.mysql.com/doc/refman/8.0/en/binary-log.html)

---

**dbctl** - Enterprise-grade MySQL backup, restore, and validation
