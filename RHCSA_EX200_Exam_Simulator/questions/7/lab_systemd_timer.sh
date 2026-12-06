#!/bin/bash
# Objective 7: Deploy, configure, and maintain systems
# LAB: Schedule a recurring job with a systemd timer unit, and verify that it ran
# Host-machine terminal only.
# NOTE: the RHEL 10 objective is "Schedule tasks using at, cron and systemd
# timer units". cleanup_lab stops and disables the timer, and removes the two
# unit files and the saved files. The lab does not start if one of the two
# unit files is already on this machine.

IS_LAB=true
LAB_ID="systemd_timer"

QUESTION="Schedule a recurring job with a systemd timer unit, and verify that it ran"
YOUTUBE_VIDEO="https://www.youtube.com/watch?v=Me6Y12-sux8"

# Lab configuration
LAB_TASK_COUNT=5

# Not in /tmp: the state must stay if the student reboots during the lab
STATE_DIR="/var/tmp/.rhcsa_lab_systemd_timer"
SERVICE_FILE="/etc/systemd/system/lab-report.service"
TIMER_FILE="/etc/systemd/system/lab-report.timer"
LAB_FILES="/root/timers.txt /root/lab_report_journal.txt"

# =============================================================================
# TASK DEFINITIONS - Each task has question, answer, and command(s)
# =============================================================================

# Task 1
TASK_1_QUESTION="Create the service unit /etc/systemd/system/lab-report.service. It must be of the type oneshot, and run the command /usr/bin/logger -t lab-report Report done"
TASK_1_ANSWER="A timer starts the service unit with the same name. The type oneshot is for a command that runs one time and stops. You can also write the file with vim: a [Unit] section with a Description, and a [Service] section with Type and ExecStart. ExecStart needs the full path of the command"
TASK_1_COMMAND_1="printf '[Unit]\nDescription=Lab report\n\n[Service]\nType=oneshot\nExecStart=/usr/bin/logger -t lab-report Report done\n' > /etc/systemd/system/lab-report.service"
TASK_1_COMMAND_2="cat /etc/systemd/system/lab-report.service"

# Task 2
TASK_2_QUESTION="Create the timer unit /etc/systemd/system/lab-report.timer. It must start lab-report.service every 5 minutes (OnCalendar), and also at boot if the system was off at a planned time (Persistent)"
TASK_2_ANSWER="OnCalendar=*:0/5 means each hour at the minute 0, then each 5 minutes. systemd-analyze calendar shows the next runs of an expression. Other examples: daily, Mon..Fri 08:00, *-*-01 02:00. Persistent=true starts a missed run at the next boot. WantedBy=timers.target in the [Install] section lets systemctl enable start the timer at boot"
TASK_2_COMMAND_1="printf '[Unit]\nDescription=Run the lab report every 5 minutes\n\n[Timer]\nOnCalendar=*:0/5\nPersistent=true\n\n[Install]\nWantedBy=timers.target\n' > /etc/systemd/system/lab-report.timer"
TASK_2_COMMAND_2="systemd-analyze calendar --iterations=3 '*:0/5'"

# Task 3
TASK_3_QUESTION="Make systemd read the new units. Then start the timer now, and make it start at each boot"
TASK_3_ANSWER="systemctl daemon-reload reads the new and changed unit files. Enable and start the timer, not the service: the timer starts the service at the planned times"
TASK_3_COMMAND_1="systemctl daemon-reload"
TASK_3_COMMAND_2="systemctl enable --now lab-report.timer"

# Task 4
TASK_4_QUESTION="Show the next run and the last run of the timer. Save the output of systemctl list-timers for lab-report.timer to /root/timers.txt"
TASK_4_ANSWER="systemctl list-timers shows the active timers: NEXT is the next run, LEFT the time until then, LAST the last run, UNIT the timer, and ACTIVATES the service that it starts. Add --all to show also the timers that are not active"
TASK_4_COMMAND_1="systemctl list-timers lab-report.timer > /root/timers.txt"
TASK_4_COMMAND_2="cat /root/timers.txt"

# Task 5
TASK_5_QUESTION="Verify that the job runs: start lab-report.service one time by hand, then save the journal of the service to /root/lab_report_journal.txt"
TASK_5_ANSWER="systemctl start runs the oneshot service now. journalctl -u shows the messages of a unit, also those of the runs that the timer started. journalctl -t lab-report shows only the lines of logger"
TASK_5_COMMAND_1="systemctl start lab-report.service"
TASK_5_COMMAND_2="journalctl -u lab-report.service > /root/lab_report_journal.txt"

# =============================================================================
# LAB IMPLEMENTATION
# =============================================================================

# The state directory is safe to use: a real directory (not a link) that only root can write
_lab_state_ok() {
    [[ -d "$STATE_DIR" && ! -L "$STATE_DIR" && "$(stat -c '%u %a' "$STATE_DIR" 2>/dev/null)" == "0 700" ]]
}

# Value of the key $3 in the section [$2] of the unit file $1 (the last line wins)
_lab_unit_value() {
    awk -v S="[$2]" -v K="$3" '
        /^[[:space:]]*[#;]/ { next }
        /^[[:space:]]*\[/ { sec = $0; gsub(/[[:space:]]/, "", sec); next }
        sec == S {
            line = $0; sub(/^[[:space:]]+/, "", line); n = index(line, "=")
            if (n) {
                k = substr(line, 1, n - 1); sub(/[[:space:]]+$/, "", k)
                if (k == K) { v = substr(line, n + 1); sub(/^[[:space:]]+/, "", v); sub(/[[:space:]]+$/, "", v) }
            }
        }
        END { if (v == "") exit 1; print v }' "$1" 2>/dev/null
}

# The calendar expression $1 starts a run every 5 minutes: the next 12 runs are 300 seconds apart, on a multiple of 5 minutes
_lab_every_5_min() {
    local times
    times=$(systemd-analyze calendar --iterations=12 "$1" 2>/dev/null \
        | awk '/Next elapse:|Iter\. #/ { for (i = 1; i < NF; i++) if ($i ~ /^[0-9]+-[0-9]+-[0-9]+$/) print $i, $(i + 1) }' \
        | date -f - +%s 2>/dev/null)
    awk 'NR > 1 && $1 - p != 300 { bad = 1 } $1 % 300 != 0 { bad = 1 } { p = $1; n++ } END { exit !(n == 12 && !bad) }' <<< "$times"
}

_lab_cleanup() {
    if _lab_state_ok && [[ -f "$STATE_DIR/created" ]]; then
        systemctl disable --now lab-report.timer &>/dev/null
        systemctl stop lab-report.service &>/dev/null
        rm -f "$SERVICE_FILE" "$TIMER_FILE"
        systemctl daemon-reload &>/dev/null
        systemctl reset-failed lab-report.service lab-report.timer &>/dev/null
    fi
    rm -f $LAB_FILES
    rm -rf "$STATE_DIR"
}

# The lab must not delete unit files that it did not make
check_prerequisites() {
    PREREQ_OK=true
    _lab_state_ok && [[ -f "$STATE_DIR/created" ]] && return
    if [[ -e "$SERVICE_FILE" || -e "$TIMER_FILE" ]]; then
        PREREQ_OK=false
        PREREQ_MESSAGE="This lab creates and then deletes $SERVICE_FILE and $TIMER_FILE. One of these files is already on this machine. Remove it or use another machine, then try again."
    fi
}

# Prepare the lab environment
prepare_lab() {
    _lab_cleanup
    mkdir -m 700 "$STATE_DIR" || return
    touch "$STATE_DIR/created"
    rm -f $LAB_FILES
}

# Check task completion - sets TASK_STATUS array
check_tasks() {
    local exec_start persistent

    # Task 0: the service is oneshot and runs logger -t lab-report Report done
    exec_start=$(_lab_unit_value "$SERVICE_FILE" Service ExecStart)
    if [[ "$(_lab_unit_value "$SERVICE_FILE" Service Type)" == "oneshot" ]] \
        && [[ "$exec_start" == *logger* && "$exec_start" == *"-t lab-report"* && "$exec_start" == *"Report done"* ]]; then
        TASK_STATUS[0]="true"
    else
        TASK_STATUS[0]="false"
    fi

    # Task 1: the timer starts every 5 minutes, is persistent, and is wanted by timers.target
    persistent=$(_lab_unit_value "$TIMER_FILE" Timer Persistent)
    if _lab_every_5_min "$(_lab_unit_value "$TIMER_FILE" Timer OnCalendar)" \
        && [[ "${persistent,,}" =~ ^(true|yes|on|1)$ ]] \
        && [[ "$(_lab_unit_value "$TIMER_FILE" Install WantedBy)" == *timers.target* ]]; then
        TASK_STATUS[1]="true"
    else
        TASK_STATUS[1]="false"
    fi

    # Task 2: the timer runs and starts at boot, and systemd uses the current unit files
    if [[ "$(systemctl is-enabled lab-report.timer 2>/dev/null)" == "enabled" ]] \
        && [[ "$(systemctl is-active lab-report.timer 2>/dev/null)" == "active" ]] \
        && [[ "$(systemctl show -p NeedDaemonReload --value lab-report.timer 2>/dev/null)" == "no" ]] \
        && [[ "$(systemctl show -p NeedDaemonReload --value lab-report.service 2>/dev/null)" == "no" ]]; then
        TASK_STATUS[2]="true"
    else
        TASK_STATUS[2]="false"
    fi

    # Task 3: the saved list-timers output has the timer and its service
    if grep -q 'lab-report\.timer' /root/timers.txt 2>/dev/null && grep -q 'lab-report\.service' /root/timers.txt 2>/dev/null; then
        TASK_STATUS[3]="true"
    else
        TASK_STATUS[3]="false"
    fi

    # Task 4: the saved journal of the service has the message of logger, so the service ran
    if grep -q 'Report done' /root/lab_report_journal.txt 2>/dev/null; then
        TASK_STATUS[4]="true"
    else
        TASK_STATUS[4]="false"
    fi
}

# Cleanup the lab environment before exit
cleanup_lab() {
    echo -e "  ${DIM}• Stopping the timer and removing lab-report.service and lab-report.timer...${RESET}"
    _lab_cleanup
    echo -e "  ${GREEN}✓ Lab environment cleaned up${RESET}"
    sleep 1
}
