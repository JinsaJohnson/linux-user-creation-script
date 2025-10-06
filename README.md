# Linux User Creation Script

Automated bash script for bulk Linux user creation with secure password generation, group management, and comprehensive audit logging.

## ✨ Features

- 🚀 **Bulk User Creation** - Process multiple users from a single text file
- 🔐 **Secure Password Generation** - Cryptographically random 16-character passwords
- 👥 **Smart Group Management** - Auto-creates groups and assigns users
- 📝 **Comprehensive Logging** - Full audit trail in `/var/log/user_management.log`
- 🔒 **Security First** - User Private Groups (UPG), restrictive permissions
- ⚡ **Error Handling** - Graceful failure recovery for batch operations

## 🚀 Quick Start

```bash
# Clone the repository
git clone https://github.com/JinsaJohnson/linux-user-creation-script.git
cd linux-user-creation-script

# Run the script
sudo bash create_users.sh users.txt
```

## 📋 Input File Format

Create a text file with one user per line:

```
username;group1,group2,group3
```

**Example (`users.txt`):**
```bash
# Development Team
light;sudo,dev,www-data
alice;sudo,docker,dev
bob;docker,dev

# Frontend Developers
charlie;www-data,dev
diana;www-data,dev
```

## 📖 How It Works

1. **Reads** user list from input file
2. **Creates** personal group for each user (User Private Group scheme)
3. **Creates** user account with home directory
4. **Assigns** supplementary groups
5. **Generates** secure random password
6. **Logs** all actions to `/var/log/user_management.log`
7. **Stores** passwords securely in `/var/secure/user_passwords.csv`

## 🔍 Verification

After running the script:

```bash
# Check user was created
id light

# Verify group memberships
groups light

# Review logs
cat /var/log/user_management.log

# View passwords (root only)
sudo cat /var/secure/user_passwords.csv
```

## 📊 Output Example

```
========================================
  User Creation Script v1.0
========================================

[SUCCESS] Created user 'light' with home directory
[SUCCESS] Added user 'light' to group 'sudo'
[SUCCESS] Added user 'light' to group 'dev'
[SUCCESS] Set password for user 'light'

========================================
Successfully created: 10
Failed: 0
Skipped: 0
========================================
```

## 🔒 Security Features

- ✅ Cryptographically secure password generation (`/dev/urandom`)
- ✅ Passwords stored with 600 permissions (owner read/write only)
- ✅ Home directories with 700 permissions (owner only)
- ✅ User Private Groups for file isolation
- ✅ Password expiration (change on first login)
- ✅ Comprehensive audit logging

## 📝 Requirements

- Ubuntu/Debian-based Linux distribution
- Root/sudo privileges
- Bash 4.0 or higher

## 📚 Full Documentation

For detailed technical explanation and implementation decisions, read the complete article:

📖 **[Read on Medium](https://medium.com/@jinsajohnson2000/automating-linux-user-management-a-comprehensive-bash-script-solution-ef90064a078a)**

The article covers:
- Design decisions and reasoning
- Security best practices
- Error handling strategy
- Troubleshooting guide
- Real-world use cases

---

*Built as part of a DevOps SysOps engineering assessment*
