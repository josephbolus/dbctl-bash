# Contributing to dbctl

Thank you for your interest in contributing to dbctl! This document provides guidelines for contributions.

## Getting Started

1. Fork the repository
2. Clone your fork: `git clone https://github.com/yourusername/dbctl.git`
3. Create a feature branch: `git checkout -b feature/your-feature-name`
4. Make your changes
5. Run the test suite: `cd tests && bash run_tests.sh`
6. Commit your changes: `git commit -am 'Add new feature'`
7. Push to your fork: `git push origin feature/your-feature-name`
8. Create a Pull Request

## Development Guidelines

### Code Style
- Follow existing bash style conventions
- Use meaningful variable names
- Add comments for complex logic
- Use `set -euo pipefail` for error handling
- Prefer `[[ ]]` over `[ ]` for conditionals
- Use 4-space indentation
- Keep functions focused and single-purpose

### Testing Requirements
- All new features must include tests
- All tests must pass before submitting PR
- Test coverage should not decrease
- Add tests to appropriate test suite file:
  - `test_dump.sh` - Backup creation tests
  - `test_restore.sh` - Restore operation tests
  - `test_validate.sh` - Validation tests
  - `test_pitr.sh` - Point-in-Time Recovery tests
  - `test_compression.sh` - Compression algorithm tests
  - `test_misc.sh` - Miscellaneous feature tests

### Documentation
- Update README.md for user-facing changes
- Update TEST.md if adding new test commands
- Add inline comments for complex functions
- Update CHANGELOG.md following Keep a Changelog format

## Submitting Pull Requests

### PR Title Format
Use conventional commits format:
- `feat:` - New features
- `fix:` - Bug fixes
- `docs:` - Documentation changes
- `test:` - Test additions or modifications
- `refactor:` - Code refactoring without behavior changes
- `perf:` - Performance improvements
- `chore:` - Maintenance tasks

Examples:
- `feat: add support for MySQL 9.0`
- `fix: correct retention policy logic for leap years`
- `docs: update installation instructions for Ubuntu 24.04`

### PR Description
Include:
- **Summary**: Brief description of changes
- **Motivation**: Why this change is needed
- **Test Results**: Output showing all 34 tests passing
- **Breaking Changes**: Any incompatible changes (if applicable)
- **Related Issues**: Link to related issues or feature requests

### Review Process
1. Automated tests run on PR creation
2. Code review by maintainers
3. Address review feedback
4. All tests must pass
5. Merge when approved by maintainer

## Running Tests

### Quick Test Run
```bash
cd tests
bash run_tests.sh
```

### Run Specific Test Suite
```bash
cd tests
bash run_tests.sh dump restore
```

### Manual Testing
See TEST.md for detailed manual testing commands.

## Reporting Issues

### Bug Reports
Include:
- **dbctl version**: Output of `bash dbctl --version`
- **Operating system**: OS and version
- **MySQL version**: Output of `mysql --version`
- **Steps to reproduce**: Numbered steps to reproduce the issue
- **Expected behavior**: What you expected to happen
- **Actual behavior**: What actually happened
- **Error messages**: Full error messages and relevant logs

### Feature Requests
Include:
- **Use case**: Describe the problem or need
- **Proposed solution**: Your suggested approach
- **Alternatives considered**: Other approaches you've considered
- **Impact**: How this affects existing functionality

## Code of Conduct

### Our Standards
- Be respectful and inclusive
- Welcome newcomers and help them learn
- Focus on constructive feedback
- Respect differing viewpoints and experiences
- Accept constructive criticism gracefully

### Unacceptable Behavior
- Harassment or discriminatory language
- Trolling, insulting comments, or personal attacks
- Publishing others' private information
- Other conduct inappropriate in a professional setting

## Development Environment

### Prerequisites
- bash 4.0+
- docker (for test environment)
- mysql client
- mysqlsh (MySQL Shell)
- tar, gzip, zstd

### Setup Test Environment
```bash
cd tests
bash setup.sh
```

### Running Development Tests
```bash
cd tests
source /tmp/dbctl_test_config/test_vars.sh
bash test_dump.sh
bash test_restore.sh
# ... etc
```

### Cleanup Test Environment
```bash
cd tests
bash teardown.sh
```

## Questions?

- Open an issue with the `question` label
- Check existing issues and documentation first
- Maintainers typically respond within 48 hours
- For security issues, see SECURITY.md (if available)

## License

By contributing to dbctl, you agree that your contributions will be licensed under the MIT License.

## Acknowledgments

Thank you for contributing to dbctl and helping make MySQL backups more reliable and secure!
