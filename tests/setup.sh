#!/usr/bin/env bash
# Test environment setup - MySQL 8.0.41 container with sakila database

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/helpers.sh"

# Configuration
MYSQL_VERSION="8.0.41"
MYSQL_IMAGE="mysql:${MYSQL_VERSION}"
CONTAINER_NAME="dbctl_test_mysql"
MYSQL_ROOT_PASSWORD="test_password"
MYSQL_PORT="33060"
MYSQL_HOST="127.0.0.1"

# Sakila database URLs
SAKILA_SCHEMA_URL="https://raw.githubusercontent.com/datacharmer/test_db/refs/heads/master/sakila/sakila-mv-schema.sql"
SAKILA_DATA_URL="https://raw.githubusercontent.com/datacharmer/test_db/refs/heads/master/sakila/sakila-mv-data.sql"

# Test directories
TEST_BACKUP_DIR="/tmp/dbctl_test_backups"
TEST_LOG_DIR="/tmp/dbctl_test_logs"
TEST_CONFIG_DIR="/tmp/dbctl_test_config"

setup_test_environment() {
    info "Setting up test environment..."

    # Check prerequisites
    info "Checking prerequisites..."
    local required_tools="docker mysql mysqladmin mysqlsh tar jq curl"
    local optional_tools="zstd expect"

    for tool in $required_tools; do
        if ! command -v "$tool" &>/dev/null; then
            error "Required tool not found: $tool"
            exit 1
        fi
    done

    for tool in $optional_tools; do
        if ! command -v "$tool" &>/dev/null; then
            warn "Optional tool not found: $tool (will use fallback methods)"
        fi
    done

    success "All required tools are available"

    # Clean up any existing test container
    if docker ps -a --format '{{.Names}}' | grep -q "^${CONTAINER_NAME}$"; then
        info "Removing existing test container..."
        docker stop "$CONTAINER_NAME" &>/dev/null || true
        docker rm "$CONTAINER_NAME" &>/dev/null || true
    fi

    # Create test directories
    info "Creating test directories..."
    mkdir -p "$TEST_BACKUP_DIR"
    mkdir -p "$TEST_LOG_DIR"
    mkdir -p "$TEST_CONFIG_DIR"
    success "Test directories created"

    # Pull MySQL image
    info "Pulling MySQL $MYSQL_VERSION image..."
    docker pull "$MYSQL_IMAGE" >/dev/null
    success "MySQL image ready"

    # Start MySQL container
    info "Starting MySQL container..."
    docker run -d \
        --name "$CONTAINER_NAME" \
        --rm \
        -e MYSQL_ROOT_PASSWORD="$MYSQL_ROOT_PASSWORD" \
        -e MYSQL_ROOT_HOST='%' \
        -p "${MYSQL_PORT}:3306" \
        "$MYSQL_IMAGE" \
        --log-bin=mysql-bin \
        --binlog-format=ROW \
        --server-id=1 \
        --gtid-mode=ON \
        --enforce-gtid-consistency=ON >/dev/null

    success "MySQL container started (port: $MYSQL_PORT)"

    # Wait for MySQL to be ready
    info "Waiting for MySQL to be ready..."
    local max_attempts=60
    local attempt=0
    local ready=false

    while [[ $attempt -lt $max_attempts ]]; do
        ((attempt++)) || true
        echo -ne "\rAttempting to connect to MySQL (attempt $attempt/$max_attempts)..."

        if mysqladmin ping -h"$MYSQL_HOST" -P"$MYSQL_PORT" -uroot -p"$MYSQL_ROOT_PASSWORD" --silent 2>/dev/null >/dev/null; then
            ready=true
            break
        fi

        sleep 1
    done

    echo "" # New line after the progress message

    if [[ "$ready" == "true" ]]; then
        success "MySQL is ready"
    else
        error "MySQL did not become ready within ${max_attempts}s"
        exit 1
    fi

    # Set up MySQL login path IMMEDIATELY after MySQL is ready
    # This allows us to use --login-path for all subsequent mysql commands
    info "Setting up MySQL login path..."

    # Remove existing login path if it exists
    mysql_config_editor remove --login-path=dbctl_test &>/dev/null || true

    # Create MySQL login path using mysql_config_editor
    # We need to automate the password input
    info "Creating MySQL login path dbctl_test..."

    # Use expect to automate mysql_config_editor (if available)
    if command -v expect &>/dev/null; then
        expect << EOF >/dev/null 2>&1
spawn mysql_config_editor set --login-path=dbctl_test --host=$MYSQL_HOST --port=$MYSQL_PORT --user=root --password
expect "Enter password:"
send "$MYSQL_ROOT_PASSWORD\r"
expect eof
EOF
        success "MySQL login path created: dbctl_test"
    else
        # Fallback: create .my.cnf file and use CNF method
        warn "expect not available, using .my.cnf fallback"
        local mycnf_file="$TEST_CONFIG_DIR/test.my.cnf"
        cat > "$mycnf_file" << EOF
[client]
host=$MYSQL_HOST
port=$MYSQL_PORT
user=root
password=$MYSQL_ROOT_PASSWORD
EOF
        chmod 600 "$mycnf_file"
        success "MySQL config file created: $mycnf_file"
    fi

    # Verify MySQL version (now using login path if available)
    if command -v expect &>/dev/null && mysql_config_editor print --login-path=dbctl_test &>/dev/null; then
        local version=$(mysql --login-path=dbctl_test -sN -e "SELECT VERSION()" 2>/dev/null)
    else
        local version=$(mysql -h"$MYSQL_HOST" -P"$MYSQL_PORT" -uroot -p"$MYSQL_ROOT_PASSWORD" -sN -e "SELECT VERSION()" 2>/dev/null)
    fi
    info "MySQL version: $version"

    # Download sakila schema and data
    info "Downloading sakila schema..."
    local schema_file="/tmp/sakila-schema.sql"
    curl -sL "$SAKILA_SCHEMA_URL" -o "$schema_file"
    success "Sakila schema downloaded"

    info "Downloading sakila data..."
    local data_file="/tmp/sakila-data.sql"
    curl -sL "$SAKILA_DATA_URL" -o "$data_file"
    success "Sakila data downloaded"

    # Load sakila database (using login path to avoid password warnings)
    info "Loading sakila schema..."
    if command -v expect &>/dev/null && mysql_config_editor print --login-path=dbctl_test &>/dev/null; then
        mysql --login-path=dbctl_test < "$schema_file" 2>/dev/null
    else
        mysql -h"$MYSQL_HOST" -P"$MYSQL_PORT" -uroot -p"$MYSQL_ROOT_PASSWORD" < "$schema_file" 2>/dev/null
    fi
    success "Sakila schema loaded"

    info "Loading sakila data..."
    if command -v expect &>/dev/null && mysql_config_editor print --login-path=dbctl_test &>/dev/null; then
        mysql --login-path=dbctl_test < "$data_file" 2>/dev/null
    else
        mysql -h"$MYSQL_HOST" -P"$MYSQL_PORT" -uroot -p"$MYSQL_ROOT_PASSWORD" < "$data_file" 2>/dev/null
    fi
    success "Sakila data loaded"

    # Verify sakila database (using login path)
    info "Verifying sakila database..."
    if command -v expect &>/dev/null && mysql_config_editor print --login-path=dbctl_test &>/dev/null; then
        local table_count=$(mysql --login-path=dbctl_test -sN -e \
            "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='sakila'" 2>/dev/null)
    else
        local table_count=$(mysql -h"$MYSQL_HOST" -P"$MYSQL_PORT" -uroot -p"$MYSQL_ROOT_PASSWORD" -sN -e \
            "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='sakila'" 2>/dev/null)
    fi
    info "Sakila has $table_count tables"

    # Get some row counts for verification (using login path)
    if command -v expect &>/dev/null && mysql_config_editor print --login-path=dbctl_test &>/dev/null; then
        local actor_count=$(mysql --login-path=dbctl_test -sN -e \
            "SELECT COUNT(*) FROM sakila.actor" 2>/dev/null)
        local film_count=$(mysql --login-path=dbctl_test -sN -e \
            "SELECT COUNT(*) FROM sakila.film" 2>/dev/null)
    else
        local actor_count=$(mysql -h"$MYSQL_HOST" -P"$MYSQL_PORT" -uroot -p"$MYSQL_ROOT_PASSWORD" -sN -e \
            "SELECT COUNT(*) FROM sakila.actor" 2>/dev/null)
        local film_count=$(mysql -h"$MYSQL_HOST" -P"$MYSQL_PORT" -uroot -p"$MYSQL_ROOT_PASSWORD" -sN -e \
            "SELECT COUNT(*) FROM sakila.film" 2>/dev/null)
    fi
    info "sakila.actor has $actor_count rows"
    info "sakila.film has $film_count rows"

    # Create test config file for dbctl
    local dbctl_config="$TEST_CONFIG_DIR/test.env"

    # Check if we created a login path or need to use CNF
    if command -v expect &>/dev/null && mysql_config_editor print --login-path=dbctl_test &>/dev/null; then
        # Use loginpath method
        cat > "$dbctl_config" << EOF
# Test configuration for dbctl
ENV=test
CRED_TYPE=loginpath
CRED_LOGIN_PATH=dbctl_test
STORAGE_PATH=$TEST_BACKUP_DIR
LOG_DIR=$TEST_LOG_DIR
RETENTION_DAYS=1
COMPRESSION_ALGO=gzip
COMPRESSION_LEVEL=3
UNIQUE=true
# UNIQUE_PREFIX defaults to ENV (test), can be overridden by environment variable
DOCKER_IMAGE=$MYSQL_IMAGE
THREADS=2
WAIT_TIMEOUT=0
LOG_ENABLED=true
EOF
        success "dbctl config file created: $dbctl_config (using loginpath)"
    else
        # Use CNF method
        local mycnf_file="$TEST_CONFIG_DIR/test.my.cnf"
        cat > "$dbctl_config" << EOF
# Test configuration for dbctl
ENV=test
CRED_TYPE=cnf
CRED_LOGIN_PATH=dbctl_test
CRED_MY_CNF=$mycnf_file
STORAGE_PATH=$TEST_BACKUP_DIR
LOG_DIR=$TEST_LOG_DIR
RETENTION_DAYS=1
COMPRESSION_ALGO=gzip
COMPRESSION_LEVEL=3
UNIQUE=true
# UNIQUE_PREFIX defaults to ENV (test), can be overridden by environment variable
DOCKER_IMAGE=$MYSQL_IMAGE
THREADS=2
WAIT_TIMEOUT=0
LOG_ENABLED=true
EOF
        success "dbctl config file created: $dbctl_config (using cnf)"
    fi

    # Export test environment variables
    local mycnf_path="${mycnf_file:-$TEST_CONFIG_DIR/test.my.cnf}"
    cat > "$TEST_CONFIG_DIR/test_vars.sh" << EOF
#!/usr/bin/env bash
# Test environment variables - source this file in tests

export TEST_MYSQL_HOST="$MYSQL_HOST"
export TEST_MYSQL_PORT="$MYSQL_PORT"
export TEST_MYSQL_USER="root"
export TEST_MYSQL_PASSWORD="$MYSQL_ROOT_PASSWORD"
export TEST_CONTAINER_NAME="$CONTAINER_NAME"
export TEST_BACKUP_DIR="$TEST_BACKUP_DIR"
export TEST_LOG_DIR="$TEST_LOG_DIR"
export TEST_CONFIG_DIR="$TEST_CONFIG_DIR"
export TEST_CONFIG_FILE="$dbctl_config"
export TEST_MYCNF_FILE="$mycnf_path"
export DBCTL_SCRIPT="$(dirname "$SCRIPT_DIR")/dbctl"
EOF
    chmod +x "$TEST_CONFIG_DIR/test_vars.sh"

    success "Test environment setup complete!"
    echo ""
    info "Container: $CONTAINER_NAME"
    info "MySQL: $MYSQL_HOST:$MYSQL_PORT"
    info "Password: $MYSQL_ROOT_PASSWORD"
    info "Database: sakila ($table_count tables)"
    info "Config: $dbctl_config"
    info "Test vars: $TEST_CONFIG_DIR/test_vars.sh"
    echo ""
    info "To connect: mysql -h$MYSQL_HOST -P$MYSQL_PORT -uroot -p$MYSQL_ROOT_PASSWORD"
    info "To source test vars: source $TEST_CONFIG_DIR/test_vars.sh"
}

# Run setup
setup_test_environment
