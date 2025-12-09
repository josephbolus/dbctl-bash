# Changelog

All notable changes to dbctl will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [2.0.0] - 2025-12-08

### Added
- **SOC2-Ready Audit Logging**: SHA256 integrity verification for backups
  - SHA256 sidecar files (`.sha256`) created alongside backups
  - Integrity verification before restore operations
  - Integrity verification before validate operations
  - Audit logging for verification events (success/failure)
  - Automatic cleanup of `.sha256` files by retention policy

- **Comprehensive Test Suite**: 34 tests across 6 test suites
  - test_dump: 7 tests (including SHA256 sidecar creation)
  - test_restore: 5 tests (including integrity verification)
  - test_validate: 5 tests (including integrity verification)
  - test_pitr: 4 tests
  - test_compression: 5 tests
  - test_misc: 8 tests

- **Test Infrastructure**: Complete test environment automation
  - Automated MySQL 8.0.41 Docker container setup
  - Sakila sample database for realistic testing
  - MySQL login path credential management
  - Test result tracking and reporting

- **Documentation**: Comprehensive user and developer documentation
  - README.md: Complete user guide with examples
  - TEST.md: Manual testing guide with standalone commands
  - tests/README.md: Test suite documentation
  - tests/QUICKSTART.md: Quick start guide
  - .claude/AGENTS.md: Technical architecture documentation

### Changed
- Enhanced `retention_apply()` function to handle SHA256 sidecar files
- Modified `dump()` to create SHA256 checksums for all backups
- Updated `restore_standard()` to verify integrity before restoring
- Updated `validate()` to verify integrity before validation
- Improved test result reporting (fixed N/A display issues)

### Fixed
- Retention policy now correctly removes backups without SHA256 files
- Test suite now properly tracks and reports all test results
- Test execution continues after individual test failures (no early exit)

### Technical Details
- **Version**: 2.0.0
- **Lines of Code**: 474 (main script) + 2,207 (test suite) = 2,681 lines
- **Test Coverage**: 34 tests, 100% passing
- **Bash Version**: 4.0+ required
- **MySQL**: 8.0+ required
- **MySQL Shell**: 8.4.7 LTS recommended (for checksum support)

### Dependencies
- bash 4.0+
- mysql (client)
- mysqlsh (MySQL Shell)
- docker (for validate mode and tests)
- tar, gzip, zstd (compression utilities)

## [1.0.0] - Previous Release

Initial release of dbctl with core backup and restore functionality.
