#!/bin/bash
# Objective 1: Understand and use essential tools
# LAB: Execute Command as Another User with su

# This is a LAB exercise
IS_LAB=true
LAB_ID="su_execute_command"

QUESTION="Execute a command as another user using su -c"
YOUTUBE_VIDEO="https://www.youtube.com/watch?v=Me6Y12-sux8"

# Lab configuration
LAB_TASK_COUNT=1

# =============================================================================
# TASK DEFINITIONS - Each task has question, answer, and command(s)
# =============================================================================

# Task 1
TASK_1_QUESTION="Run 'whoami' command as 'opsuser' user and save output to ~/i_am"
TASK_1_ANSWER="-c option allows running single command as specified user"
TASK_1_COMMAND_1="su - opsuser -c 'whoami' > ~/i_am"

# Prepare the lab environment
# Not the user operator: on RHEL that is a system account (UID 11) with the home directory /root
prepare_lab() {
    echo -e "  ${DIM}• Creating test user opsuser...${RESET}"
    userdel -r opsuser 2>/dev/null
    useradd -m opsuser 2>/dev/null
    echo "opsuser:password123" | chpasswd 2>/dev/null
    sleep 0.3
    
    echo -e "  ${DIM}• Removing existing output file...${RESET}"
    rm -f ~/i_am 2>/dev/null
    sleep 0.3
}

# Check task completion - sets TASK_STATUS array
check_tasks() {
    # Task 0: Check if ~/i_am exists with 'opsuser'
    if [[ -f ~/i_am ]]; then
        local file_content=$(cat ~/i_am 2>/dev/null | tr -d '[:space:]')
        if [[ "$file_content" == "opsuser" ]]; then
            TASK_STATUS[0]="true"
        else
            TASK_STATUS[0]="false"
        fi
    else
        TASK_STATUS[0]="false"
    fi
}

# Cleanup the lab environment before exit
cleanup_lab() {
    echo -e "  ${DIM}• Cleaning up lab environment...${RESET}"
    userdel -r opsuser 2>/dev/null
    rm -f ~/i_am 2>/dev/null
    echo -e "  ${GREEN}✓ Lab environment cleaned up${RESET}"
    sleep 1
}
