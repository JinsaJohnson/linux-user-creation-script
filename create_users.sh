#!/bin/bash

################################################################################
# Script Name: create_users.sh
# Description: Automated user and group creation script
# Author: SysOps Engineering Team
# Version: 1.0
# Usage: sudo bash create_users.sh <user_list_file>
#
# IMPORTANT: This script does NOT use 'set -e' to allow batch processing
# of multiple users. Individual errors are handled gracefully with proper
# logging and the script continues to process remaining users.
################################################################################

# Script configuration
readonly SCRIPT_VERSION="1.0"
readonly LOG_FILE="/var/log/user_management.log"
readonly PASSWORD_FILE="/var/secure/user_passwords.csv"
readonly MIN_PASSWORD_LENGTH=12
readonly MAX_PASSWORD_LENGTH=16

# Color codes for terminal output
readonly RED='\033[0;31m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[1;33m'
readonly BLUE='\033[0;34m'
readonly NC='\033[0m' # No Color

# Exit codes
readonly EXIT_SUCCESS=0
readonly EXIT_ERROR=1
readonly EXIT_NOT_ROOT=2
readonly EXIT_FILE_NOT_FOUND=3
readonly EXIT_FILE_NOT_READABLE=4

################################################################################
# Function: log_message
# Description: Logs messages with timestamp to both console and log file
# Parameters: $1 - Log level (INFO/ERROR/SUCCESS/WARNING)
#            $2 - Message to log
# Returns: 0 always
################################################################################
log_message() {
    local level="$1"
    local message="$2"
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    local log_entry="[${timestamp}] [${level}] ${message}"

    # Write to log file (suppress errors if file not writable yet)
    echo "${log_entry}" >> "${LOG_FILE}" 2>/dev/null || true

    # Also output to console with appropriate color
    case "${level}" in
        ERROR)
            echo -e "${RED}[ERROR]${NC} ${message}" >&2
            ;;
        SUCCESS)
            echo -e "${GREEN}[SUCCESS]${NC} ${message}"
            ;;
        WARNING)
            echo -e "${YELLOW}[WARNING]${NC} ${message}"
            ;;
        INFO)
            echo -e "${BLUE}[INFO]${NC} ${message}"
            ;;
        *)
            echo "[${level}] ${message}"
            ;;
    esac
}

################################################################################
# Function: generate_password
# Description: Generates a cryptographically secure random password
# Returns: Random password string via stdout
# Security: Uses /dev/urandom for cryptographic randomness
################################################################################
generate_password() {
    local length="${MAX_PASSWORD_LENGTH}"

    # Generate password with mixed complexity requirements
    # Character set: A-Z, a-z, 0-9, and safe special characters
    local password=$(tr -dc 'A-Za-z0-9!@#$%^&*()_+-=' < /dev/urandom | head -c "${length}")

    echo "${password}"
}

################################################################################
# Function: validate_username
# Description: Validates username against POSIX standards
# Parameters: $1 - Username to validate
# Returns: 0 if valid, 1 if invalid
################################################################################
validate_username() {
    local username="$1"

    # Check if empty
    if [[ -z "${username}" ]]; then
        return 1
    fi

    # POSIX compliant username validation:
    # - Must start with lowercase letter or underscore
    # - Can contain lowercase letters, digits, underscores, and hyphens
    # - Maximum 32 characters (Linux standard)
    if [[ ! "${username}" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]]; then
        return 1
    fi

    return 0
}

################################################################################
# Function: setup_environment
# Description: Creates required directories and initializes files
# Returns: 0 on success, 1 on failure
################################################################################
setup_environment() {
    log_message "INFO" "Setting up script environment..."

    # Create /var/secure directory if needed
    if [[ ! -d "/var/secure" ]]; then
        if mkdir -p /var/secure 2>/dev/null; then
            chmod 700 /var/secure
            log_message "SUCCESS" "Created /var/secure directory with permissions 700"
        else
            log_message "ERROR" "Failed to create /var/secure directory"
            return 1
        fi
    fi

    # Ensure log directory exists
    local log_dir=$(dirname "${LOG_FILE}")
    if [[ ! -d "${log_dir}" ]]; then
        if mkdir -p "${log_dir}" 2>/dev/null; then
            log_message "SUCCESS" "Created log directory ${log_dir}"
        else
            log_message "ERROR" "Failed to create log directory"
            return 1
        fi
    fi

    # Initialize or verify log file
    if touch "${LOG_FILE}" 2>/dev/null; then
        chmod 644 "${LOG_FILE}"
        log_message "INFO" "Log file initialized: ${LOG_FILE}"
    else
        echo "ERROR: Cannot write to log file ${LOG_FILE}" >&2
        return 1
    fi

    # Initialize password file with CSV header
    if echo "username,password" > "${PASSWORD_FILE}" 2>/dev/null; then
        chmod 600 "${PASSWORD_FILE}"
        log_message "SUCCESS" "Password file initialized with secure permissions (600)"
    else
        log_message "ERROR" "Failed to create password file"
        return 1
    fi

    return 0
}

################################################################################
# Function: group_exists
# Description: Checks if a group exists on the system
# Parameters: $1 - Group name
# Returns: 0 if exists, 1 if not
################################################################################
group_exists() {
    local group_name="$1"
    getent group "${group_name}" >/dev/null 2>&1
    return $?
}

################################################################################
# Function: user_exists
# Description: Checks if a user exists on the system
# Parameters: $1 - Username
# Returns: 0 if exists, 1 if not
################################################################################
user_exists() {
    local username="$1"
    id "${username}" >/dev/null 2>&1
    return $?
}

################################################################################
# Function: create_group
# Description: Creates a system group if it doesn't exist
# Parameters: $1 - Group name
# Returns: 0 on success or if already exists, 1 on failure
################################################################################
create_group() {
    local group_name="$1"

    # Validate group name (similar rules to username)
    if [[ -z "${group_name}" ]] || [[ ! "${group_name}" =~ ^[a-z_][a-z0-9_-]*$ ]]; then
        log_message "ERROR" "Invalid group name: '${group_name}'"
        return 1
    fi

    # Check if group already exists
    if group_exists "${group_name}"; then
        log_message "INFO" "Group '${group_name}' already exists"
        return 0
    fi

    # Create the group
    if groupadd "${group_name}" 2>/dev/null; then
        log_message "SUCCESS" "Created group '${group_name}'"
        return 0
    else
        log_message "ERROR" "Failed to create group '${group_name}'"
        return 1
    fi
}

################################################################################
# Function: create_user_account
# Description: Creates user with personal group and home directory
# Parameters: $1 - Username
# Returns: 0 on success, 1 on failure
################################################################################
create_user_account() {
    local username="$1"

    # Validate username
    if ! validate_username "${username}"; then
        log_message "ERROR" "Invalid username format: '${username}'"
        return 1
    fi

    # Check if user already exists
    if user_exists "${username}"; then
        log_message "WARNING" "User '${username}' already exists - skipping"
        return 1
    fi

    # Create personal group (User Private Group scheme)
    if ! create_group "${username}"; then
        log_message "ERROR" "Failed to create personal group for '${username}'"
        return 1
    fi

    # Create user account
    # -m: create home directory
    # -g: set primary group to personal group
    # -s: set shell to bash
    if useradd -m -g "${username}" -s /bin/bash "${username}" 2>/dev/null; then
        log_message "SUCCESS" "Created user '${username}' with home directory"
    else
        log_message "ERROR" "Failed to create user '${username}'"
        return 1
    fi

    # Set secure home directory permissions (owner only)
    if chmod 700 "/home/${username}" 2>/dev/null; then
        log_message "SUCCESS" "Set permissions 700 on /home/${username}"
    else
        log_message "WARNING" "Failed to set permissions on /home/${username}"
    fi

    # Ensure correct ownership
    if chown "${username}:${username}" "/home/${username}" 2>/dev/null; then
        log_message "SUCCESS" "Set ownership for /home/${username}"
    else
        log_message "WARNING" "Failed to set ownership on /home/${username}"
    fi

    return 0
}

################################################################################
# Function: assign_supplementary_groups
# Description: Adds user to additional groups
# Parameters: $1 - Username
#            $2 - Comma-separated list of group names
# Returns: 0 on success (even if some groups fail)
################################################################################
assign_supplementary_groups() {
    local username="$1"
    local groups_string="$2"

    # Return if no groups specified
    if [[ -z "${groups_string}" ]]; then
        return 0
    fi

    # Remove all whitespace and split by comma
    local cleaned_groups=$(echo "${groups_string}" | tr -d '[:space:]')

    # Convert comma-separated string to array
    IFS=',' read -ra group_array <<< "${cleaned_groups}"

    local group_success_count=0
    local group_fail_count=0

    # Process each group
    for group in "${group_array[@]}"; do
        # Skip empty group names
        if [[ -z "${group}" ]]; then
            continue
        fi

        # Create group if it doesn't exist
        create_group "${group}"

        # Add user to group (append mode to preserve existing groups)
        if usermod -aG "${group}" "${username}" 2>/dev/null; then
            log_message "SUCCESS" "Added user '${username}' to group '${group}'"
            ((group_success_count++))
        else
            log_message "ERROR" "Failed to add user '${username}' to group '${group}'"
            ((group_fail_count++))
        fi
    done

    log_message "INFO" "Group assignment for '${username}': ${group_success_count} succeeded, ${group_fail_count} failed"

    return 0
}

################################################################################
# Function: set_user_password
# Description: Generates and sets password for user
# Parameters: $1 - Username
# Returns: 0 on success, 1 on failure
################################################################################
set_user_password() {
    local username="$1"
    local password

    # Generate secure random password
    password=$(generate_password)

    # Set password using chpasswd (more secure than passwd with echo)
    if echo "${username}:${password}" | chpasswd 2>/dev/null; then
        log_message "SUCCESS" "Set password for user '${username}'"
    else
        log_message "ERROR" "Failed to set password for user '${username}'"
        return 1
    fi

    # Store password in secure file
    if echo "${username},${password}" >> "${PASSWORD_FILE}" 2>/dev/null; then
        log_message "INFO" "Password stored securely for '${username}'"
    else
        log_message "ERROR" "Failed to store password for '${username}'"
        return 1
    fi

    # Force password change on first login (security best practice)
    if passwd -e "${username}" >/dev/null 2>&1; then
        log_message "INFO" "Password expiration set for '${username}' (must change on first login)"
    else
        log_message "WARNING" "Failed to set password expiration for '${username}'"
    fi

    return 0
}

################################################################################
# Function: process_user
# Description: Complete user creation workflow
# Parameters: $1 - Username
#            $2 - Comma-separated list of groups
# Returns: 0 on success, 1 on failure
################################################################################
process_user() {
    local username="$1"
    local groups="$2"

    log_message "INFO" "Processing user: ${username}"

    # Step 1: Create user account with personal group
    if ! create_user_account "${username}"; then
        return 1
    fi

    # Step 2: Assign supplementary groups
    if ! assign_supplementary_groups "${username}" "${groups}"; then
        log_message "WARNING" "Some group assignments failed for '${username}'"
    fi

    # Step 3: Set password
    if ! set_user_password "${username}"; then
        log_message "ERROR" "Password setup failed for '${username}'"
        return 1
    fi

    log_message "SUCCESS" "User '${username}' fully configured"
    echo "----------------------------------------"

    return 0
}

################################################################################
# Function: process_input_file
# Description: Reads and processes user list file
# Parameters: $1 - Path to input file
# Returns: 0 on success, 1 on failure
################################################################################
process_input_file() {
    local input_file="$1"
    local line_number=0
    local users_processed=0
    local users_succeeded=0
    local users_failed=0
    local users_skipped=0

    log_message "INFO" "Starting to process input file: ${input_file}"

    # Read file line by line
    # The || [ -n "$line" ] ensures last line is processed even without newline
    while IFS= read -r line || [[ -n "${line}" ]]; do
        ((line_number++))

        # Skip empty lines
        if [[ -z "${line}" ]] || [[ "${line}" =~ ^[[:space:]]*$ ]]; then
            continue
        fi

        # Skip comment lines (starting with #)
        if [[ "${line}" =~ ^[[:space:]]*# ]]; then
            continue
        fi

        ((users_processed++))

        # Parse line: split by semicolon
        if [[ "${line}" =~ ^([^;]+)\;(.*)$ ]]; then
            local username="${BASH_REMATCH[1]}"
            local groups="${BASH_REMATCH[2]}"

            # Trim whitespace from username
            username=$(echo "${username}" | xargs)
            groups=$(echo "${groups}" | xargs)

        else
            # Handle lines with username but no groups
            if [[ "${line}" =~ ^([^;]+)$ ]]; then
                username=$(echo "${BASH_REMATCH[1]}" | xargs)
                groups=""
            else
                log_message "WARNING" "Line ${line_number}: Invalid format - skipping"
                ((users_skipped++))
                continue
            fi
        fi

        # Validate username is not empty
        if [[ -z "${username}" ]]; then
            log_message "WARNING" "Line ${line_number}: Empty username - skipping"
            ((users_skipped++))
            continue
        fi

        # Process the user
        if process_user "${username}" "${groups}"; then
            ((users_succeeded++))
        else
            ((users_failed++))
        fi

    done < "${input_file}"

    # Print summary
    echo ""
    log_message "INFO" "========================================"
    log_message "INFO" "User Creation Summary"
    log_message "INFO" "========================================"
    log_message "INFO" "Total lines in file: ${line_number}"
    log_message "INFO" "Users processed: ${users_processed}"
    log_message "INFO" "Successfully created: ${users_succeeded}"
    log_message "INFO" "Failed: ${users_failed}"
    log_message "INFO" "Skipped: ${users_skipped}"
    log_message "INFO" "========================================"

    return 0
}

################################################################################
# Function: print_banner
# Description: Displays script header with version info
################################################################################
print_banner() {
    echo "========================================"
    echo "  User Creation Script v${SCRIPT_VERSION}"
    echo "========================================"
    echo "Log file: ${LOG_FILE}"
    echo "Password file: ${PASSWORD_FILE}"
    echo "========================================"
    echo ""
}

################################################################################
# Function: validate_prerequisites
# Description: Validates script can run (root, file exists, etc.)
# Parameters: $1 - Input file path
# Returns: Appropriate exit code
################################################################################
validate_prerequisites() {
    local input_file="$1"

    # Check if running as root
    if [[ "${EUID}" -ne 0 ]]; then
        echo -e "${RED}ERROR: This script must be run as root (use sudo)${NC}" >&2
        echo "Usage: sudo bash $0 <user_list_file>"
        return ${EXIT_NOT_ROOT}
    fi

    # Check if file argument provided
    if [[ -z "${input_file}" ]]; then
        echo -e "${RED}ERROR: No input file specified${NC}" >&2
        echo "Usage: sudo bash $0 <user_list_file>"
        echo "Example: sudo bash $0 users.txt"
        return ${EXIT_ERROR}
    fi

    # Check if file exists
    if [[ ! -f "${input_file}" ]]; then
        echo -e "${RED}ERROR: File '${input_file}' not found${NC}" >&2
        return ${EXIT_FILE_NOT_FOUND}
    fi

    # Check if file is readable
    if [[ ! -r "${input_file}" ]]; then
        echo -e "${RED}ERROR: File '${input_file}' is not readable${NC}" >&2
        return ${EXIT_FILE_NOT_READABLE}
    fi

    return ${EXIT_SUCCESS}
}

################################################################################
# MAIN SCRIPT EXECUTION
################################################################################
main() {
    local input_file="$1"

    # Display banner
    print_banner

    # Validate prerequisites
    validate_prerequisites "${input_file}"
    local validation_result=$?
    if [[ ${validation_result} -ne ${EXIT_SUCCESS} ]]; then
        exit ${validation_result}
    fi

    # Setup environment (directories, files)
    if ! setup_environment; then
        echo -e "${RED}ERROR: Failed to setup environment${NC}" >&2
        exit ${EXIT_ERROR}
    fi

    # Log script start
    log_message "INFO" "Script v${SCRIPT_VERSION} started by user: $(whoami)"
    log_message "INFO" "Input file: ${input_file}"
    log_message "INFO" "Hostname: $(hostname)"
    log_message "INFO" "Date: $(date)"

    # Process the input file
    if process_input_file "${input_file}"; then
        log_message "SUCCESS" "Script execution completed successfully"
    else
        log_message "ERROR" "Script execution completed with errors"
        exit ${EXIT_ERROR}
    fi

    # Final messages
    echo ""
    echo -e "${GREEN}✓ Script completed successfully!${NC}"
    echo ""
    echo "Next steps:"
    echo "  1. Review logs: ${LOG_FILE}"
    echo "  2. Distribute passwords securely from: ${PASSWORD_FILE}"
    echo "  3. Verify user accounts with: id <username>"
    echo ""

    exit ${EXIT_SUCCESS}
}

# Execute main function with all arguments
main "$@"
